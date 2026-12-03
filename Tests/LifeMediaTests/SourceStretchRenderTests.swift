import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"] == "1"))
func stretchSavedSourceWindowMatchesPreviewAndDecodedExport() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("life-stretch-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("Original.wav")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
    buffer.frameLength = 48000
    for i in 0..<48000 {
        let amplitude: Double = i < 12000 || i >= 36000 ? 0 : 0.25
        let value = Float(amplitude * sin(2 * .pi * 440 * Double(i) / 48000))
        buffer.floatChannelData![0][i] = value; buffer.floatChannelData![1][i] = value
    }
    do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
    let original = try Data(contentsOf: url)
    let asset = MediaAsset(url: url, kind: .audio, duration: .init(value: 1, timescale: 1))
    let clip = Clip(assetID: asset.id, duration: .init(value: 1, timescale: 2), sourceStart: .init(value: 1, timescale: 4), preservesPitch: false)
    let document = ProjectDocument(sequence: .init(tracks: [.init(name: "Audio", kind: .audio, clips: [clip])]), assets: [asset])
    let stretched = try SourceStretchEditing.proposal(clipID: clip.id, duration: .init(value: 1, timescale: 1), in: document)
    let package = root.appendingPathComponent("Stretch.lifeedit")
    try ProjectPackage.write(stretched.document, to: package)
    let reopened = try ProjectPackage.read(from: package)
    let pipeline = MediaPipeline(), snapshot = ProjectSnapshot(document: reopened)
    let preview = try await pipeline.prepare(snapshot)
    #expect(abs(try await preview.playerItem.asset.load(.duration).seconds - 1) < 1.0 / 48000)
    let measurement = try await pipeline.measure(snapshot)
    let destination = root.appendingPathComponent("Export.wav")
    try await pipeline.export(snapshot, to: destination, options: .init(format: .wav))
    let delivered = try AVAudioFile(forReading: destination)
    #expect(delivered.length == 48000)
    let output = try #require(AVAudioPCMBuffer(pcmFormat: delivered.processingFormat, frameCapacity: 48000))
    try delivered.read(into: output)
    let samples = try #require(output.floatChannelData?[0])
    let region = (4800..<43200).map { samples[$0] }
    let peak = region.map { abs($0) }.max()!
    #expect(abs(20 * log10(Double(peak)) - measurement.peakDBFS) < 0.1)
    let crossings = zip(region, region.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
    #expect(abs(Double(crossings) / 0.8 - 220) < 3)
    #expect(try Data(contentsOf: url) == original)
}
