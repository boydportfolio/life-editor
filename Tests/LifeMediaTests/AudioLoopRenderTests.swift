import Testing
import Foundation
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"] == "1"))
func audioLoopNativeCrossfadeKeepsSourceAndRendersContinuousSamples() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("life-loop-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("tone.wav")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
    buffer.frameLength = 48000
    for frame in 0..<48000 {
        for channel in 0..<2 { buffer.floatChannelData![channel][frame] = Float(0.2 * sin(Double(frame) * 2 * .pi * 400 / 48000)) }
    }
    do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
    let originalBytes = try Data(contentsOf: url), pipeline = MediaPipeline()
    let asset = try await pipeline.probe(url).asset
    let clip = Clip(assetID: asset.id, duration: .init(value: 1, timescale: 1))
    let original = ProjectDocument(sequence: .init(settings: .init(width: 64, height: 64), tracks: [.init(name: "Loop", kind: .audio, clips: [clip])]), assets: [asset])
    let loop = try AudioLoopEditing.repeating(clipID: clip.id, count: 3, crossfade: .init(value: 1, timescale: 5), curve: .linear, in: original)
    let package = directory.appendingPathComponent("Loop.lifeedit")
    try ProjectPackage.write(loop, to: package)
    let reopened = try ProjectPackage.read(from: package); #expect(reopened == loop)
    let snapshot = ProjectSnapshot(document: reopened)
    let measured = try await pipeline.measure(snapshot)
    #expect(abs(measured.peakDBFS - 20 * log10(0.2)) < 0.02)
    let output = directory.appendingPathComponent("loop.wav")
    try await pipeline.export(snapshot, to: output, options: .init(format: .wav))
    let decoded = try AVAudioFile(forReading: output)
    #expect(decoded.length == 124800) // 1 + 2 × (1 − 0.2) seconds.
    let samples = try #require(AVAudioPCMBuffer(pcmFormat: decoded.processingFormat, frameCapacity: AVAudioFrameCount(decoded.length)))
    try decoded.read(into: samples)
    let channel = try #require(samples.floatChannelData?[0])
    var maximumError = 0.0
    for frame in 64..<(Int(samples.frameLength) - 64) {
        let expected = 0.2 * sin(Double(frame) * 2 * .pi * 400 / 48000)
        maximumError = max(maximumError, abs(Double(channel[frame]) - expected))
    }
    #expect(maximumError < 0.003)
    #expect(try Data(contentsOf: url) == originalBytes)
}
