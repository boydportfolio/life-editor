import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

private func pitchRampInput(_ url: URL, seconds: Int = 6, changing: Bool = false, chirp: Bool = false) throws {
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096))
    let file = try AVAudioFile(forWriting: url, settings: format.settings.merging([AVLinearPCMIsNonInterleaved: false]) { _, new in new })
    var first = 0
    while first < seconds * 48000 {
        let count = min(4096, seconds * 48000 - first); buffer.frameLength = AVAudioFrameCount(count)
        for index in 0..<count {
            let frame = first + index
            let frequency = changing ? [440.0, 660, 880][min(2, frame / 96000)] : 440
            let time = Double(frame) / 48000
            let phase = chirp ? 2 * .pi * (400 * time + 25 * time * time) : 2 * .pi * frequency * time
            let value = Float(0.2 * sin(phase))
            buffer.floatChannelData![0][index] = value; buffer.floatChannelData![1][index] = -value
        }
        try file.write(from: buffer); first += count
    }
}
private func pitchRampSamples(_ url: URL) throws -> ([Float], [Float]) {
    let file = try AVAudioFile(forReading: url)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
    try file.read(into: buffer)
    let count = Int(buffer.frameLength)
    return (Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: count)),
            Array(UnsafeBufferPointer(start: buffer.floatChannelData![1], count: count)))
}
private func pitchRampFrequency(_ samples: [Float], center: Double, window: Double = 0.12) -> Double {
    let first = max(0, Int((center - window / 2) * 48000))
    let last = min(samples.count, Int((center + window / 2) * 48000))
    guard last > first + 1 else { return 0 }
    let region = samples[first..<last]
    let crossings = zip(region, region.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
    return Double(crossings) * 48000 / Double(region.count)
}
private func pitchRampRMS(_ samples: ArraySlice<Float>) -> Double {
    sqrt(samples.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, samples.count)))
}
private func pitchRampTransition(_ samples: [Float], near expected: Double, from: Double, to: Double) -> Double {
    func energy(center: Int, frequency: Double) -> Double {
        let omega = 2 * Double.pi * frequency / 48000
        let coefficient = 2 * cos(omega)
        var previous = 0.0, beforePrevious = 0.0
        for frame in (center - 512)..<(center + 512) {
            let next = Double(samples[frame]) + coefficient * previous - beforePrevious
            beforePrevious = previous; previous = next
        }
        return previous * previous + beforePrevious * beforePrevious - coefficient * previous * beforePrevious
    }
    let first = max(512, Int((expected - 0.25) * 48000))
    let last = min(samples.count - 512, Int((expected + 0.25) * 48000))
    for frame in stride(from: first, to: last, by: 128) where energy(center: frame, frequency: to) >= energy(center: frame, frequency: from) {
        return Double(frame) / 48000
    }
    return -.infinity
}

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"] == "1"))
func pitchLockedRampHoldsPitchAndStereoAcrossRatesWithExactOutputClock() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-pitch-ramp-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("Original.wav"); try pitchRampInput(source)
    let original = try Data(contentsOf: source)
    for (start, end) in [(0.5, 2.0), (2.0, 0.5), (0.25, 4.0), (4.0, 0.25), (1.0, 1.0)] {
        let output = root.appendingPathComponent("\(start)-\(end).wav")
        try await PitchLockedRamp.render(input: source, output: output, sourceFrames: 288000, startRate: start, endRate: end)
        let (left, right) = try pitchRampSamples(output)
        let wanted = try AudioRetimingOperation.speedRamp(startRate: start, endRate: end).outputFrameCount(sourceFrames: 288000)
        #expect(left.count == wanted && right.count == wanted)
        let duration = Double(wanted) / 48000
        for fraction in [0.15, 0.5, 0.85] {
            #expect(abs(pitchRampFrequency(left, center: duration * fraction) - 440) < 12)
        }
        #expect(pitchRampRMS(left[2400..<7200]) > 0.05)
        #expect(pitchRampRMS(left[(left.count - 7200)..<(left.count - 2400)]) > 0.05)
        let stereoError = stride(from: 0, to: left.count, by: 197).map { abs(left[$0] + right[$0]) }.max() ?? 0
        #expect(stereoError < 0.0001)
        for first in stride(from: 4800, to: left.count - 4800, by: 2400) {
            #expect(pitchRampRMS(left[first..<(first + 2400)]) > 0.02)
        }
    }
    #expect(try Data(contentsOf: source) == original)
}

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"] == "1"))
func pitchLockedRampTracksSourceRegionsAndCancellationProtectsFiles() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-pitch-ramp-clock-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("Original.wav"); try pitchRampInput(source, changing: true)
    let original = try Data(contentsOf: source), output = root.appendingPathComponent("Ramp.wav")
    try await PitchLockedRamp.render(input: source, output: output, sourceFrames: 288000, startRate: 0.5, endRate: 2)
    let (samples, _) = try pitchRampSamples(output)
    let duration = Double(samples.count) / 48000
    // Invert the linear-rate integral at the centers of three source regions.
    for (position, frequency) in [(1.0, 440.0), (3.0, 660.0), (5.0, 880.0)] {
        let a = 0.75, b = 0.5, fraction = position / 6 * 1.25
        let u = (-b + sqrt(b * b + 4 * a * fraction)) / (2 * a)
        #expect(abs(pitchRampFrequency(samples, center: duration * u) - frequency) < 12)
    }
    for (position, first, second) in [(2.0, 440.0, 660.0), (4.0, 660.0, 880.0)] {
        let fraction = position / 6 * 1.25
        let u = (-0.5 + sqrt(0.25 + 3 * fraction)) / 1.5
        let expected = duration * u
        let transition = pitchRampTransition(samples, near: expected, from: first, to: second)
        #expect(abs(transition - expected) < 0.05)
    }
    let cancelled = root.appendingPathComponent("Cancelled.wav")
    var didCancel = false
    let job = Task { @MainActor in
        try await PitchLockedRamp.render(input: source, output: cancelled, sourceFrames: 288000, startRate: 0.5, endRate: 2) { value in
            if value >= 0.2 { withUnsafeCurrentTask { $0?.cancel() } }
        }
    }
    do {
        try await job.value
    } catch is CancellationError { didCancel = true }
    #expect(didCancel && !FileManager.default.fileExists(atPath: cancelled.path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".pitch-") })
    #expect(try Data(contentsOf: source) == original)
    #expect(try Data(contentsOf: output).count > 0)
}

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"] == "1"))
func pitchLockedRampPreservesLocalChirpPitchAtIntegralSourcePositions() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-pitch-chirp-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("Chirp.wav"), output = root.appendingPathComponent("Ramp.wav")
    try pitchRampInput(source, chirp: true)
    try await PitchLockedRamp.render(input: source, output: output, sourceFrames: 288000, startRate: 0.5, endRate: 2)
    let (left, right) = try pitchRampSamples(output)
    let duration = Double(left.count) / 48000
    for fraction in [0.15, 0.5, 0.85] {
        let sourceTime = 6 * (0.5 * fraction + 0.75 * fraction * fraction) / 1.25
        let expected = 400 + 50 * sourceTime
        #expect(abs(pitchRampFrequency(left, center: duration * fraction) - expected) < 20)
    }
    let stereoError = stride(from: 0, to: left.count, by: 197).map { abs(left[$0] + right[$0]) }.max() ?? 0
    #expect(stereoError < 0.0001)
}

@Test func pitchLockedRampHandlesSubGrainWindowsAndUnityIsSamplePreserving() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-pitch-short-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    for count in [1, 32, 1024] {
        let source = root.appendingPathComponent("\(count).wav")
        let data = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
        data.frameLength = AVAudioFrameCount(count)
        for frame in 0..<count {
            let value = Float(0.2 * sin(Double(frame) * 0.25) + 0.1)
            data.floatChannelData![0][frame] = value; data.floatChannelData![1][frame] = -value
        }
        do { let file = try AVAudioFile(forWriting: source, settings: format.settings.merging([AVLinearPCMIsNonInterleaved: false]) { _, new in new }); try file.write(from: data) }
        for rate in [1.0, 0.25, 4] {
            let wanted = try AudioRetimingOperation.speedRamp(startRate: rate, endRate: rate).outputFrameCount(sourceFrames: Int64(count))
            guard wanted > 0 else { continue }
            let output = root.appendingPathComponent("\(count)-\(rate).wav")
            try await PitchLockedRamp.render(input: source, output: output, sourceFrames: Int64(count), startRate: rate, endRate: rate)
            let (left, right) = try pitchRampSamples(output)
            #expect(left.count == wanted && left.allSatisfy(\.isFinite))
            #expect(zip(left, right).allSatisfy { abs($0 + $1) < 0.0001 })
            if rate == 1 {
                let error = (0..<count).map { abs(left[$0] - data.floatChannelData![0][$0]) }.max() ?? 0
                #expect(error < 0.00001)
            }
        }
    }
}

@Test func pitchLockedRampRejectsInvalidRatesAndExistingDestinationBeforeRendering() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-pitch-ramp-invalid-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let source = root.appendingPathComponent("Source.wav"), output = root.appendingPathComponent("Existing.wav")
    let bytes = Data([1, 2, 3]); try bytes.write(to: output)
    do { try await PitchLockedRamp.render(input: source, output: output, sourceFrames: 48000, startRate: 0.5, endRate: 2); Issue.record("Replaced an existing destination") }
    catch {}
    #expect(try Data(contentsOf: output) == bytes)
    do { try await PitchLockedRamp.render(input: source, output: root.appendingPathComponent("New.wav"), sourceFrames: 48000, startRate: .nan, endRate: 2); Issue.record("Accepted an invalid rate") }
    catch DerivedMediaError.invalidOperation {}
}
