import Foundation
@preconcurrency import AVFoundation
import CryptoKit
import LifeCore

/// A regenerable post-sum PCM soundtrack. Clip/track routing and saved master
/// gain are supplied by the immutable input mix, and must not be applied again.
struct PreparedMasterMix:Sendable {
    let url:URL
    let lease:CacheLease
}
enum MasterMixPreparation {
    static func render(asset: AVAsset, mix: AVAudioMix, duration: RationalTime,
                       settings: MasterLimiterSettings, identity: Data,
                       directory: URL? = nil,
                       progress: (@MainActor @Sendable (Double) -> Void)? = nil) async throws -> PreparedMasterMix {
        try Task.checkCancellation()
        guard settings.isValid, settings.isEnabled, duration > .zero, duration.seconds <= 86400 else { throw MasterLimiterError.invalidSettings }
        let wanted = Int64((duration.seconds * 48000).rounded())
        guard wanted > 0 else { throw MediaError.emptySequence }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        var key = Data("master-sum-v1|\(duration)|".utf8)
        key.append(identity); key.append(try encoder.encode(settings))
        let hash = SHA256.hash(data: key).map { String(format: "%02x", $0) }.joined()
        let root = directory ?? CacheStorage.directories[3]
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var cached = root.appendingPathComponent(hash + ".wav")
        var lease=CacheLease([cached])
        if FileManager.default.fileExists(atPath: cached.path) {
            if let file=try? AVAudioFile(forReading:cached),file.length==wanted,
               file.processingFormat.sampleRate==48000,file.processingFormat.channelCount==2 {
                try Task.checkCancellation()
                return .init(url:cached,lease:lease)
            }
            // Leave a possibly active reader alone. Normal cache cleanup can
            // remove the malformed file once its leases are gone.
            cached=root.appendingPathComponent(hash+"-repair-"+UUID().uuidString+".wav")
            lease=CacheLease([cached])
        }
        let staging = root.appendingPathComponent(".master-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: staging) }
        let files = MasterMixFiles(spool: staging.appendingPathComponent("limited.wav"), output: staging.appendingPathComponent("output.wav"),
                                   wanted: wanted, settings: settings)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false])
        output.audioMix = mix; output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { try? FileManager.default.removeItem(at: staging); throw MediaError.exportUnavailable }
        reader.add(output)
        let io = BlockingAssetReader(reader: reader, output: output, label: "life.master-mix.read")
        do {
            return try await withTaskCancellationHandler {
                try await files.begin()
                try await io.start()
                var reported = -1.0
                while let sample = try await io.next().buffer {
                    try Task.checkCancellation()
                    let written = try await files.append(ReaderSample(buffer: sample))
                    let fraction = min(0.79, 0.79 * Double(written) / Double(wanted))
                    if fraction - reported >= 0.01 { await progress?(fraction); reported = fraction }
                }
                try await io.requireCompleted(); await io.cancelAndWait()
                let correction = try await files.finishSpool()
                var written: Int64 = 0
                while written < wanted {
                    try Task.checkCancellation()
                    written = try await files.copyCorrected(gain: correction)
                    let fraction = 0.8 + 0.19 * Double(written) / Double(wanted)
                    if fraction - reported >= 0.01 { await progress?(fraction); reported = fraction }
                }
                await files.close()
                try Task.checkCancellation()
                if FileManager.default.fileExists(atPath: cached.path) { try? FileManager.default.removeItem(at: files.output) }
                else {
                    do {try FileManager.default.moveItem(at: files.output, to: cached)}
                    catch {
                        // A concurrent renderer may install the same immutable
                        // key after the existence check. Never replace its file.
                        guard FileManager.default.fileExists(atPath:cached.path) else{throw error}
                        let installed=try AVAudioFile(forReading:cached)
                        guard installed.length==wanted,installed.processingFormat.sampleRate==48000,
                              installed.processingFormat.channelCount==2 else{throw error}
                    }
                }
                try? FileManager.default.removeItem(at: staging)
                await progress?(1)
                try Task.checkCancellation()
                return .init(url:cached,lease:lease)
            } onCancel: { io.cancel(); files.cancel() }
        } catch {
            await io.cancelAndWait(); await files.close()
            try? FileManager.default.removeItem(at: staging)
            throw error
        }
    }
}

/// Fixed 5 ms lookahead, linked stereo gain and an explicit release. A later
/// whole-file oversampled check corrects residual intersample peaks uniformly.
struct MasterMixLimiter {
    static let lookahead = 240
    private var ring = [StereoSample](repeating: .zero, count: lookahead + 1)
    private var peaks: [(Int64, Double)] = []
    private var head = 0
    private var input: Int64 = 0
    private var gain = 1.0
    private let ceiling: Double
    private let release: Double
    init(settings: MasterLimiterSettings) {
        ceiling = pow(10, settings.ceilingDBTP / 20)
        release = 1 - exp(-1 / (48000 * settings.releaseMS / 1000))
    }
    mutating func push(_ sample: StereoSample) -> StereoSample? {
        ring[Int(input % Int64(ring.count))] = sample
        let peak = max(abs(sample.left), abs(sample.right))
        while peaks.count > head && peaks.last!.1 <= peak { peaks.removeLast() }
        peaks.append((input, peak))
        let output = input - Int64(Self.lookahead); input += 1
        guard output >= 0 else { return nil }
        while head < peaks.count && peaks[head].0 < output { head += 1 }
        let maximum = peaks[head].1
        let target = maximum > ceiling ? ceiling / maximum : 1
        if target < gain { gain = target } else { gain += (target - gain) * release }
        if head > 4096 { peaks.removeFirst(head); head = 0 }
        let value = ring[Int(output % Int64(ring.count))]
        return .init(left: max(-ceiling, min(ceiling, value.left * gain)), right: max(-ceiling, min(ceiling, value.right * gain)))
    }
}

private final class MasterMixFiles: @unchecked Sendable {
    private let worker = BlockingIOWorker(label: "life.master-mix.pcm")
    private let lock = NSLock()
    private var cancelled = false
    private let spool: URL
    let output: URL
    private let wanted: Int64
    private let ceiling: Double
    private var limiter: MasterMixLimiter
    private var writer: AVAudioFile?
    private var input: AVAudioFile?
    private var final: AVAudioFile?
    private var written: Int64 = 0
    private var copied: Int64 = 0
    private var buffered = 0
    private var trueLeft = TruePeakDetector(), trueRight = TruePeakDetector()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    private var scratch: AVAudioPCMBuffer?
    init(spool: URL, output: URL, wanted: Int64, settings: MasterLimiterSettings) {
        self.spool = spool; self.output = output; self.wanted = wanted
        limiter = MasterMixLimiter(settings: settings); ceiling = pow(10, settings.ceilingDBTP / 20)
    }
    func cancel() { lock.withLock { cancelled = true } }
    private func check() throws { if lock.withLock({ cancelled }) { throw CancellationError() } }
    func begin() async throws {
        try await worker.run { [self] in
            try check()
            writer = try AVAudioFile(forWriting: spool, settings: format.settings.merging([AVLinearPCMIsNonInterleaved: false]) { _, new in new })
            scratch = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)
        }
    }
    private func write(_ sample: StereoSample) throws {
        guard let scratch else { throw MediaError.exportUnavailable }
        trueLeft.sample(sample.left); trueRight.sample(sample.right)
        scratch.floatChannelData![0][buffered] = Float(sample.left)
        scratch.floatChannelData![1][buffered] = Float(sample.right)
        buffered += 1
        if buffered == 4096 { scratch.frameLength = 4096; try writer!.write(from: scratch); buffered = 0 }
    }
    private func process(_ left: Double, _ right: Double) throws {
        guard left.isFinite, right.isFinite else { throw MediaError.unsupported("Non-finite master mix samples") }
        if let value = limiter.push(.init(left: left, right: right)) { try write(value) }
        written += 1
    }
    func append(_ sample: ReaderSample) async throws -> Int64 {
        try await worker.run { [self] in
            try check()
            guard let sample = sample.buffer else { return written }
            let frames = CMSampleBufferGetNumSamples(sample)
            guard frames >= 0, frames <= 131072 else { throw MediaError.exportUnavailable }
            if frames == 0 { return written }
            let time = CMSampleBufferGetPresentationTimeStamp(sample)
            guard time.isNumeric, time.seconds.isFinite, abs(time.seconds) <= 172800,
                  let data = CMSampleBufferGetDataBuffer(sample), CMBlockBufferGetDataLength(data) >= frames * 8 else { throw MediaError.exportUnavailable }
            let position = Int64((time.seconds * 48000).rounded())
            while written < min(wanted, position) {
                if written % 4096 == 0 { try check() }
                try process(0, 0)
            }
            var values = [Float](repeating: 0, count: frames * 2)
            let status = values.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: frames * 8, destination: $0.baseAddress!) }
            guard status == noErr else { throw MediaError.exportUnavailable }
            let skip = min(frames, max(0, Int(written - position)))
            if skip < frames {
                for frame in skip..<frames where written < wanted {
                    if frame % 4096 == 0 { try check() }
                    try process(Double(values[frame * 2]), Double(values[frame * 2 + 1]))
                }
            }
            return written
        }
    }
    func finishSpool() async throws -> Double {
        try await worker.run { [self] in
            try check()
            while written < wanted { if written % 4096 == 0 { try check() }; try process(0, 0) }
            for _ in 0..<MasterMixLimiter.lookahead { if let sample = limiter.push(.zero) { try write(sample) } }
            if buffered > 0 { scratch!.frameLength = AVAudioFrameCount(buffered); try writer!.write(from: scratch!); buffered = 0 }
            writer = nil
            input = try AVAudioFile(forReading: spool)
            guard input!.length == wanted else { throw MediaError.exportUnavailable }
            final = try AVAudioFile(forWriting: output, settings: format.settings.merging([AVLinearPCMIsNonInterleaved: false]) { _, new in new })
            let actual = max(trueLeft.finishedPeak, trueRight.finishedPeak)
            return actual > ceiling ? ceiling / actual : 1
        }
    }
    func copyCorrected(gain: Double) async throws -> Int64 {
        try await worker.run { [self] in
            try check()
            guard let input, let final, let scratch else { throw MediaError.exportUnavailable }
            let count = AVAudioFrameCount(min(4096, wanted - copied))
            try input.read(into: scratch, frameCount: count)
            guard scratch.frameLength == count else { throw MediaError.exportUnavailable }
            for channel in 0..<2 { for frame in 0..<Int(count) { scratch.floatChannelData![channel][frame] *= Float(gain) } }
            try final.write(from: scratch); copied += Int64(count)
            return copied
        }
    }
    func close() async {
        worker.enqueue { [self] in writer = nil; input = nil; final = nil; scratch = nil }
        await worker.fence()
    }
}
