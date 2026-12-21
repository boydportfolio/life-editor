import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeEditor

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func regeneratedPreparationKeepsSharedAssetAndTrimmedClipReferences() async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-recover-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("source.wav")
    let format=try #require(AVAudioFormat(standardFormatWithSampleRate:48000,channels:1))
    let pcm=try #require(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:24000))
    pcm.frameLength=24000
    for frame in 0..<Int(pcm.frameLength){pcm.floatChannelData![0][frame]=Float(frame)/48000}
    do {
        let writer=try AVAudioFile(forWriting:url,settings:format.settings)
        try writer.write(from:pcm)
    }
    let source=MediaAsset(url:url,kind:.audio,duration:.init(value:1,timescale:2))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse)
    let missing=MediaAsset(url:url,kind:.audio,duration:source.duration,
                           preparedURL:root.appendingPathComponent("missing.wav"),derivation:recipe)
    let quarter=RationalTime(value:1,timescale:4)
    let left=Clip(assetID:missing.id,duration:quarter)
    let right=Clip(assetID:missing.id,start:quarter,duration:quarter,sourceStart:quarter)
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Sound",kind:.audio,clips:[left,right])]),assets:[source,missing])
    let store=EditorStore()
    store.replace(original)
    #expect(store.canRegeneratePreparedMedia)
    store.regeneratePreparedMedia()
    let task=try #require(store.importTask)
    await task.value
    let restored=try #require(store.document.assets.first(where:{$0.id==missing.id})?.preparedURL)
    defer{try? FileManager.default.removeItem(at:restored)}
    #expect(restored != missing.preparedURL && FileManager.default.fileExists(atPath:restored.path))
    #expect(store.document.sequence==original.sequence)
    #expect(ProjectPackage.missingAssets(in:store.document).isEmpty)
    #expect(!store.canRegeneratePreparedMedia)
    store.undo()
    #expect(store.document==original)
}
