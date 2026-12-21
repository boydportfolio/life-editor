import Foundation
@preconcurrency import AVFoundation
import Accelerate
import LifeCore

/// Local waveform-similarity overlap-add time stretching. A common stereo lag
/// preserves channel coherence; grains retain their original sample rate/pitch.
/// Analysis centers follow the rate integral, with <=512-frame alignment search.
/// See Verhelst/Roelands, ICASSP 1993, doi:10.1109/ICASSP.1993.319366.
enum PitchLockedRamp {
    static func render(input: URL, output: URL, sourceFrames: Int64,
                       startRate: Double, endRate: Double,
                       progress: (@MainActor @Sendable (Double) -> Void)? = nil) async throws {
        let operation = AudioRetimingOperation.speedRamp(startRate: startRate, endRate: endRate)
        let outputFrames = try operation.outputFrameCount(sourceFrames: sourceFrames)
        guard outputFrames > 0 else { throw DerivedMediaError.invalidOperation }
        guard input.isFileURL, output.isFileURL, input.standardizedFileURL != output.standardizedFileURL,
              !FileManager.default.fileExists(atPath: output.path) else { throw MediaError.exportUnavailable }
        let staging = output.deletingLastPathComponent().appendingPathComponent(".pitch-ramp-" + UUID().uuidString + ".wav")
        let renderer = PitchRampRenderer(input: input, output: staging, sourceFrames: sourceFrames,
                                         outputFrames: outputFrames, operation: operation)
        var installed = false
        do {
            try await withTaskCancellationHandler {
                try await renderer.start()
                var written: Int64 = 0
                var reported = -1.0
                while written < outputFrames {
                    try Task.checkCancellation()
                    written = try await renderer.step()
                    let fraction = Double(written) / Double(outputFrames)
                    if fraction - reported >= 0.01 { await progress?(fraction); reported = fraction }
                }
                await renderer.close()
                try Task.checkCancellation()
                try FileManager.default.moveItem(at: staging, to: output)
                installed = true
                try Task.checkCancellation()
            } onCancel: { renderer.cancel() }
        } catch {
            await renderer.close()
            try? FileManager.default.removeItem(at: staging)
            if installed { try? FileManager.default.removeItem(at: output) }
            throw error
        }
    }
}

/// All file handles and bounded DSP buffers belong to this serial native worker.
/// At most one 3072-frame source window and a 2048-frame overlap ring are needed;
/// source length never determines memory use. Awaiting every hop bounds queued work.
private final class PitchRampRenderer: @unchecked Sendable {
    private static let window = 2048
    private static let hop = 512
    private static let search = 512
    private let worker = BlockingIOWorker(label: "life.pitch-locked-ramp")
    private let lock = NSLock()
    private var cancelled = false
    private let inputURL: URL
    private let outputURL: URL
    private let sourceFrames: Int64
    private let outputFrames: Int64
    private let operation: AudioRetimingOperation
    private var source: AVAudioFile?
    private var destination: AVAudioFile?
    private var readBuffer: AVAudioPCMBuffer?
    private var writeBuffer: AVAudioPCMBuffer?
    private var written: Int64 = 0
    private var nextGrainStart = -Int64(PitchRampRenderer.window / 2)
    private var previousLeft: [Float]?
    private var previousRight: [Float]?
    private var overlapLeft = [Double](repeating: 0, count: PitchRampRenderer.window)
    private var overlapRight = [Double](repeating: 0, count: PitchRampRenderer.window)
    private var overlapWeight = [Double](repeating: 0, count: PitchRampRenderer.window)
    private let windowWeights: [Double]

    init(input: URL, output: URL, sourceFrames: Int64, outputFrames: Int64, operation: AudioRetimingOperation) {
        inputURL = input; outputURL = output; self.sourceFrames = sourceFrames
        self.outputFrames = outputFrames; self.operation = operation
        windowWeights = (0..<PitchRampRenderer.window).map { index -> Double in
            let phase = 2.0 * Double.pi * (Double(index) + 0.5) / Double(PitchRampRenderer.window)
            return 0.5 - 0.5 * cos(phase)
        }
    }
    func cancel() { lock.withLock { cancelled = true } }
    private func checkCancellation() throws { if lock.withLock({ cancelled }) { throw CancellationError() } }
    func start() async throws {
        try await worker.run { [self] in
            try checkCancellation()
            let input = try AVAudioFile(forReading: inputURL, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard input.length == sourceFrames, input.processingFormat.sampleRate == 48000,
                  input.processingFormat.channelCount == 2,
                  let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2),
                  let scratch = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: AVAudioFrameCount(Self.window + 2 * Self.search)),
                  let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Self.hop)) else { throw MediaError.exportUnavailable }
            source = input; readBuffer = scratch; writeBuffer = output
            destination = try AVAudioFile(forWriting: outputURL, settings: format.settings.merging([AVLinearPCMIsNonInterleaved: false]) { _, new in new })
        }
    }
    private func readWindow(from first: Int64) throws -> (left: [Float], right: [Float]) {
        guard let source, let readBuffer else { throw MediaError.exportUnavailable }
        let length = Self.window + 2 * Self.search
        var left = [Float](repeating: 0, count: length), right = left
        // Reflect only the grain's context beyond the selected source edges.
        // A positive alignment lag near the tail must not create uncovered output
        // frames; reflected context keeps amplitude and stereo coherence intact.
        let mapped: [Int64]?
        let validFirst: Int64
        let validLast: Int64
        if first >= 0, first + Int64(length) <= sourceFrames {
            mapped = nil; validFirst = first; validLast = first + Int64(length)
        } else {
            let period = max(1, 2 * (sourceFrames - 1))
            let indices = (0..<length).map { frame -> Int64 in
                let wrapped = ((first + Int64(frame)) % period + period) % period
                return min(wrapped, period - wrapped)
            }
            mapped = indices
            validFirst = indices.min()!; validLast = indices.max()! + 1
        }
        let count = AVAudioFrameCount(validLast - validFirst)
        guard count <= length else { throw MediaError.exportUnavailable }
        source.framePosition = validFirst
        try source.read(into: readBuffer, frameCount: count)
        try checkCancellation()
        guard readBuffer.frameLength == count, let samples = readBuffer.floatChannelData else { throw MediaError.exportUnavailable }
        if let mapped {
            for frame in 0..<length {
                let index = Int(mapped[frame] - validFirst)
                left[frame] = samples[0][index]; right[frame] = samples[1][index]
            }
        } else {
            left.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: samples[0], count: length) }
            right.withUnsafeMutableBufferPointer { $0.baseAddress!.update(from: samples[1], count: length) }
        }
        return (left, right)
    }
    private func alignment(left: [Float], right: [Float]) -> Int {
        guard let previousLeft, let previousRight else { return Self.search }
        let overlap = Self.window - Self.hop
        return previousLeft.withUnsafeBufferPointer { oldLeft in
            previousRight.withUnsafeBufferPointer { oldRight in
                left.withUnsafeBufferPointer { nextLeft in
                    right.withUnsafeBufferPointer { nextRight in
                        let referenceLeft = oldLeft.baseAddress!.advanced(by: Self.hop)
                        let referenceRight = oldRight.baseAddress!.advanced(by: Self.hop)
                        func dot(_ a: UnsafePointer<Float>, _ b: UnsafePointer<Float>, stride: Int) -> Float {
                            var result: Float = 0
                            vDSP_dotpr(a, vDSP_Stride(stride), b, vDSP_Stride(stride), &result, vDSP_Length(overlap / stride))
                            return result
                        }
                        func score(_ offset: Int, stride: Int) -> Double {
                            let a = nextLeft.baseAddress!.advanced(by: offset), b = nextRight.baseAddress!.advanced(by: offset)
                            let referenceEnergy = Double(dot(referenceLeft, referenceLeft, stride: stride) + dot(referenceRight, referenceRight, stride: stride))
                            let candidateEnergy = Double(dot(a, a, stride: stride) + dot(b, b, stride: stride))
                            let denominator = sqrt(referenceEnergy * candidateEnergy)
                            guard denominator > 1e-12 else { return -2 - Double(abs(offset - Self.search)) * 1e-7 }
                            let correlation = Double(dot(referenceLeft, a, stride: stride) + dot(referenceRight, b, stride: stride)) / denominator
                            return min(1, correlation) - Double(abs(offset - Self.search)) * 1e-7
                        }
                        var best = Self.search, bestScore = score(Self.search, stride: 8)
                        for candidate in Swift.stride(from: 0, through: Self.search * 2, by: 8) {
                            let value = score(candidate, stride: 8)
                            if value > bestScore { best = candidate; bestScore = value }
                        }
                        let coarse = best
                        bestScore = score(best, stride: 4)
                        for candidate in max(0, coarse - 8)...min(Self.search * 2, coarse + 8) {
                            let value = score(candidate, stride: 4)
                            if value > bestScore { best = candidate; bestScore = value }
                        }
                        return best
                    }
                }
            }
        }
    }
    private func addGrain(at start: Int64) throws {
        try checkCancellation()
        let center = max(0, start + Int64(Self.window / 2))
        let sourceCenter: Double
        if center <= outputFrames {
            sourceCenter = operation.sourcePosition(outputFrame: center, sourceFrames: sourceFrames, outputFrames: outputFrames)
        } else if case .speedRamp(_, let endRate) = operation {
            sourceCenter = Double(sourceFrames) + Double(center - outputFrames) * endRate
        } else { throw DerivedMediaError.invalidOperation }
        let desired = Int64(sourceCenter.rounded()) - Int64(Self.window / 2)
        let first = desired - Int64(Self.search)
        let data = try readWindow(from: first)
        let offset = alignment(left: data.left, right: data.right)
        let grainLeft = Array(data.left[offset..<(offset + Self.window)])
        let grainRight = Array(data.right[offset..<(offset + Self.window)])
        for frame in 0..<Self.window {
            let position = Int(start + Int64(frame) - written)
            guard position >= 0, position < Self.window else { continue }
            let weight = windowWeights[frame]
            overlapLeft[position] += Double(grainLeft[frame]) * weight
            overlapRight[position] += Double(grainRight[frame]) * weight
            overlapWeight[position] += weight
        }
        previousLeft = grainLeft; previousRight = grainRight
    }
    func step() async throws -> Int64 {
        try await worker.run { [self] in
            try checkCancellation()
            guard let destination, let writeBuffer else { throw MediaError.exportUnavailable }
            while nextGrainStart <= written {
                try addGrain(at: nextGrainStart)
                nextGrainStart += Int64(Self.hop)
            }
            let count = Int(min(Int64(Self.hop), outputFrames - written))
            writeBuffer.frameLength = AVAudioFrameCount(count)
            for frame in 0..<count {
                let weight = overlapWeight[frame]
                guard weight > 1e-12 else { throw MediaError.exportUnavailable }
                writeBuffer.floatChannelData![0][frame] = Float(overlapLeft[frame] / weight)
                writeBuffer.floatChannelData![1][frame] = Float(overlapRight[frame] / weight)
            }
            try destination.write(from: writeBuffer)
            written += Int64(count)
            for frame in 0..<(Self.window - count) {
                overlapLeft[frame] = overlapLeft[frame + count]
                overlapRight[frame] = overlapRight[frame + count]
                overlapWeight[frame] = overlapWeight[frame + count]
            }
            for frame in (Self.window - count)..<Self.window { overlapLeft[frame] = 0; overlapRight[frame] = 0; overlapWeight[frame] = 0 }
            return written
        }
    }
    func close() async {
        worker.enqueue { [self] in destination = nil; source = nil; readBuffer = nil; writeBuffer = nil }
        await worker.fence()
    }
}
