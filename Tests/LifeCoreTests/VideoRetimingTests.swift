import Foundation
import Testing
@testable import LifeCore

@MainActor @Test func videoRetimingRecipesPreserveKindOriginalsAndUndoPackageRoundTrip()throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("video-retiming-core-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let original=root.appendingPathComponent("Original.mov"),movie=root.appendingPathComponent("Prepared.mov")
    try Data([1,2,3]).write(to:original);try Data([3,2,1]).write(to:movie)
    let asset=MediaAsset(url:original,kind:.video,duration:.init(value:4,timescale:1))
    let clip=Clip(assetID:asset.id,start:.init(value:1,timescale:1),duration:.init(value:2,timescale:1),sourceStart:.init(value:1,timescale:1),volume:.init(baseValue:0.5),visual:.init(rotationDegrees:10))
    let document=ProjectDocument(sequence:.init(settings:.init(frameRate:.init(numerator:24000,denominator:1001)),tracks:[.init(name:"Video",kind:.video,clips:[clip])]),assets:[asset])
    let recipe=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.reverse,in:document)
    #expect(recipe.outputKind == .video && recipe.videoFrameRate==document.sequence.settings.frameRate)
    let prepared=MediaAsset(url:original,kind:.video,duration:recipe.outputDuration!,preparedURL:movie,derivation:recipe)
    let edited=try DerivedMediaEditing.replacing(clipID:clip.id,with:prepared,in:document)
    let changed=edited.sequence.tracks[0].clips[0]
    #expect(changed.visual==clip.visual && changed.volume==clip.volume && changed.start==clip.start)
    let again=try DerivedMediaEditing.recipe(clipID:clip.id,operation:.speedRamp(startRate:0.5,endRate:1.5),preservesPitch:true,in:edited)
    #expect(again.sourceAssetID==asset.id && again.sourceStart==clip.sourceStart && again.sourceDuration==clip.duration && again.preservesPitch==true)
    let package=root.appendingPathComponent("Collected.lifeedit")
    try ProjectPackage.collect(edited,to:package)
    let reopened=try ProjectPackage.read(from:package)
    #expect(reopened.assets[1].kind == .video && reopened.assets[1].derivation==recipe)
    #expect(ProjectPackage.missingAssets(in:reopened).isEmpty)
    let relinked=try ProjectPackage.relinkingPrepared(edited,assetID:prepared.id,to:movie,kind:.video,duration:prepared.duration)
    #expect(relinked==edited)
    #expect(throws:DerivedMediaError.missingPreparation){try ProjectPackage.relinkingPrepared(edited,assetID:prepared.id,to:movie,kind:.audio,duration:prepared.duration)}
    let editor=ProjectEditor(document:document);try editor.perform(.replace(edited));editor.undo();#expect(editor.document==document);editor.redo();#expect(editor.document==edited)
}

@Test func videoRetimingLegacyAudioAndInvalidVideoRecipesAreProtected()throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/video.mov"),kind:.video,duration:.init(value:2,timescale:1))
    let audio=DerivedMediaRecipe(sourceAssetID:asset.id,sourceStart:.zero,sourceDuration:asset.duration,operation:.reverse)
    let legacyData=try JSONEncoder().encode(audio)
    #expect(try JSONDecoder().decode(DerivedMediaRecipe.self,from:legacyData).outputKind == .audio)
    var invalid=audio;invalid.videoFrameRate = .init(numerator:1000)
    #expect(throws:DerivedMediaError.invalidOperation){try invalid.validate(source:asset)}
    invalid=audio;invalid.preservesPitch=true
    #expect(throws:DerivedMediaError.invalidOperation){try invalid.validate(source:asset)}
    var source=asset;source.kind = .audio
    invalid=audio;invalid.videoFrameRate = .init()
    #expect(throws:DerivedMediaError.invalidOperation){try invalid.validate(source:source)}
    #expect(ProjectDocument.currentVersion>=19)
}

@Test func preparedLinkedVideoAndAudioShareOneReplacementAndClock()throws {
    let source=MediaAsset(url:URL(fileURLWithPath:"/tmp/linked-source.mov"),kind:.video,duration:.init(value:2,timescale:1))
    let link=UUID()
    var picture=Clip(assetID:source.id,duration:source.duration)
    picture.linkID=link;picture.audioEnabled=false
    var audio=Clip(assetID:source.id,duration:source.duration)
    audio.linkID=link
    let sequential=ProjectDocument(sequence:.init(tracks:[
        .init(name:"Picture",kind:.video,clips:[picture]),.init(name:"Sound",kind:.audio,clips:[audio])
    ]),assets:[source])
    let recipe=try DerivedMediaEditing.recipe(clipID:audio.id,operation:.speedRamp(startRate:1,endRate:3),in:sequential)
    #expect(recipe.outputKind == .video && recipe.outputDuration == .init(value:1,timescale:1))
    let prepared=MediaAsset(url:source.url,kind:.video,duration:recipe.outputDuration!,
                            preparedURL:URL(fileURLWithPath:"/tmp/linked-prepared.mov"),derivation:recipe)
    let result=try DerivedMediaEditing.replacing(clipID:audio.id,with:prepared,in:sequential)
    let clips=result.sequence.tracks.flatMap(\.clips)
    #expect(clips.allSatisfy{$0.assetID==prepared.id && $0.duration==prepared.duration && $0.linkID==link})
    #expect(clips.first?.audioEnabled==false && result.assets.count==2)
}
