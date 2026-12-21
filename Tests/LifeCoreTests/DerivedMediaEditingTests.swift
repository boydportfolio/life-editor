import Foundation
import Testing
@testable import LifeCore

private func derivativeFixture() -> (ProjectDocument,Clip,MediaAsset) {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/derived-original.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    let clip=Clip(name:"Master",assetID:asset.id,start:.init(value:2,timescale:1),duration:.init(value:2,timescale:1),sourceStart:.init(value:1,timescale:1),volume:.init(baseValue:0.75,points:[.init(time:.zero,value:0),.init(time:.init(value:1,timescale:1),value:1)]),audio:.init(pan:0.2))
    return (ProjectDocument(sequence:.init(tracks:[.init(name:"Music",kind:.audio,clips:[clip])]),assets:[asset]),clip,asset)
}
private func preparedAsset(source:MediaAsset,recipe:DerivedMediaRecipe)->MediaAsset {
    .init(url:source.url,kind:.audio,duration:recipe.outputDuration!,preparedURL:URL(fileURLWithPath:"/tmp/derived-prepared.wav"),derivation:recipe)
}

@Test @MainActor func derivedMediaPreservesTimelineEnvelopesAndReeditsOriginalRecipe() throws {
    let (document,clip,source)=derivativeFixture()
    let recipe=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.speedRamp(startRate:0.5,endRate:1.5),in:document)
    let prepared=preparedAsset(source:source,recipe:recipe)
    let result=try DerivedMediaEditing.replacing(clipID:clip.id,with:prepared,in:document)
    let changed=result.sequence.tracks[0].clips[0]
    #expect(changed.id==clip.id && changed.start==clip.start && changed.volume==clip.volume && changed.opacity==clip.opacity && changed.audio==clip.audio)
    #expect(changed.sourceStart == .zero && changed.speed==1 && changed.duration==clip.duration)
    #expect(result.assets.first==source && result.assets.last?.url==source.url)
    let next=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.speedRamp(startRate:1,endRate:3),in:result)
    #expect(next.sourceAssetID==source.id && next.sourceStart==clip.sourceStart && next.sourceDuration==clip.duration)
    #expect(next.outputDuration == .init(value:1,timescale:1))
    let shortened=try DerivedMediaEditing.replacing(clipID:clip.id,with:preparedAsset(source:source,recipe:next),in:result)
    #expect(shortened.sequence.tracks[0].clips[0].volume.points.last?.time == .init(value:1,timescale:2))

    #expect(try ProjectDocument.decode(result.encoded())==result)
    let editor=ProjectEditor(document:document)
    try editor.perform(.replace(result));editor.undo();#expect(editor.document==document)
    editor.redo();#expect(editor.document==result)
}

@Test func derivedMediaRejectsUnsafeSourceClockAndMissingRequiredMedia() throws {
    let (original,clip,source)=derivativeFixture()
    var document=original
    document.sequence.tracks[0].clips[0].linkID=UUID()
    #expect(throws:DerivedMediaError.linked){try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)}
    document=original;document.sequence.tracks[0].clips[0].effects=[NativeEffectRegistry.make("life.adjust.saturation")]
    #expect(throws:DerivedMediaError.styled){try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)}
    document=original;document.sequence.markers=[.init(time:.zero,clipID:clip.id)]
    #expect(throws:DerivedMediaError.sourceMarkers){try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)}
    document=original;document.sequence.tracks[0].isLocked=true
    #expect(throws:DocumentError.lockedTrack){try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)}
    let recipe=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:original)
    var prepared=preparedAsset(source:source,recipe:recipe);prepared.preparedURL=nil
    #expect(throws:DerivedMediaError.invalidOperation){try DerivedMediaEditing.replacing(clipID:clip.id,with:prepared,in:original)}
    prepared=preparedAsset(source:source,recipe:recipe)
    document=try DerivedMediaEditing.replacing(clipID:clip.id,with:prepared,in:original)
    document.sequence.tracks[0].clips[0].duration = .init(value:1,timescale:1)
    #expect(throws:DerivedMediaError.trimmedDerivative){try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)}
    #expect(throws:DerivedMediaError.invalidOperation){try AudioRetimingOperation.speedRamp(startRate:Double.nan,endRate:1).outputFrameCount(sourceFrames:48000)}
}

@Test func derivedMediaCollectionSharesOriginalAndPreparedRelinkIsExplicit() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-derived-package-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let original=root.appendingPathComponent("Original.wav"),processed=root.appendingPathComponent("Reverse.wav"),replacement=root.appendingPathComponent("Replacement.wav")
    try Data([1,2,3]).write(to:original);try Data([3,2,1]).write(to:processed);try Data([3,2,1]).write(to:replacement)
    let source=MediaAsset(url:original,kind:.audio,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse)
    let prepared=MediaAsset(url:original,kind:.audio,duration:source.duration,preparedURL:processed,derivation:recipe)
    let clip=Clip(assetID:prepared.id,duration:prepared.duration)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Reverse",kind:.audio,clips:[clip])]),assets:[source,prepared])
    let package=root.appendingPathComponent("Portable.lifeedit")
    try ProjectPackage.collect(document,to:package)
    let reopened=try ProjectPackage.read(from:package)
    #expect(reopened.assets[0].url==reopened.assets[1].url)
    #expect(reopened.assets[1].preparedURL != reopened.assets[1].url)
    #expect(reopened.assets[1].derivation==recipe && ProjectPackage.missingAssets(in:reopened).isEmpty)
    #expect(throws:DerivedMediaError.missingPreparation){try ProjectPackage.relinking(document,assetID:prepared.id,to:replacement)}
    try FileManager.default.removeItem(at:processed)
    #expect(ProjectPackage.missingAssets(in:document).map(\.id)==[prepared.id])
    let relinked=try ProjectPackage.relinkingPrepared(document,assetID:prepared.id,to:replacement,kind:.audio,duration:source.duration)
    #expect(relinked.assets[1].url==original && relinked.assets[1].preparedURL==replacement)
    #expect(throws:DerivedMediaError.missingPreparation){try ProjectPackage.relinkingPrepared(document,assetID:prepared.id,to:replacement,kind:.audio,duration:.init(value:2,timescale:1))}
    let tooShort=try source.duration.checkedSubtracting(.init(value:1,timescale:48000))
    #expect(throws:DerivedMediaError.missingPreparation){
        try ProjectPackage.relinkingPrepared(document,assetID:prepared.id,to:replacement,kind:.audio,duration:tooShort)
    }
    var legacy=ProjectDocument(assets:[source]);legacy.version=11
    let encoded=try JSONEncoder().encode(legacy)
    #expect(try ProjectDocument.decode(encoded).version==ProjectDocument.currentVersion)
}

@Test func derivedMediaAcceptsDetachedVideoBackedAudioWithoutChangingVideo() throws {
    var (document,audio,source)=derivativeFixture()
    source.kind = .video
    document.assets=[source]
    let video=Clip(name:"Camera",assetID:source.id,duration:source.duration)
    document.sequence.tracks.insert(.init(name:"Camera",kind:.video,clips:[video]),at:0)
    audio.assetID=source.id
    document.sequence.tracks[1].clips=[audio]
    let recipe=try DerivedMediaEditing.recipe(clipID:audio.id,operation:.reverse,in:document)
    let derived=preparedAsset(source:source,recipe:recipe)
    let result=try DerivedMediaEditing.replacing(clipID:audio.id,with:derived,in:document)
    #expect(result.sequence.tracks[0]==document.sequence.tracks[0])
    #expect(result.sequence.tracks[1].clips[0].assetID==derived.id && derived.kind == .audio)
    #expect(result.assets[0]==source)
}

@Test func preparedReverseMapsSourcePointAndRangeAndCanBeReedited()throws {
    var (document,clip,source)=derivativeFixture()
    document.sequence.markers=[
        .init(time:.init(value:1,timescale:1),clipID:clip.id),
        .init(time:.init(value:5,timescale:4),duration:.init(value:1,timescale:2),clipID:clip.id)
    ]
    let reverse=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)
    let reversed=try DerivedMediaEditing.replacing(clipID:clip.id,with:preparedAsset(source:source,recipe:reverse),in:document)
    #expect(reversed.sequence.markers[0].time == .init(value:95999,timescale:48000))
    #expect(reversed.sequence.markers[1].time == .init(value:5,timescale:4))
    #expect(reversed.sequence.markers[1].duration == .init(value:1,timescale:2))
    let forward=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.speedRamp(startRate:1,endRate:1),in:reversed)
    let restored=try DerivedMediaEditing.replacing(clipID:clip.id,with:preparedAsset(source:source,recipe:forward),in:reversed)
    #expect(restored.sequence.markers[0].time == .zero)
    #expect(restored.sequence.markers[1].time == .init(value:1,timescale:4))
    #expect(restored.sequence.markers[1].duration == .init(value:1,timescale:2))
}
