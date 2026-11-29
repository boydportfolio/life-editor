import Foundation
import Testing
@testable import LifeCore

@Test func clipMasksValidateFiniteContainedGeometryAndFeather() {
    #expect(ClipMask().isValid)
    #expect(ClipMask(shape:.ellipse,x:0,y:0,width:1,height:1,feather:0.5,inverted:true).isValid)
    let invalid:[ClipMask]=[
        .init(x:-0.01), .init(y:-0.01), .init(x:1), .init(y:1),
        .init(width:0), .init(height:0), .init(width:-0.1), .init(height:-0.1),
        .init(x:0,width:1.001), .init(y:0,height:1.001),
        .init(x:0.8,width:0.3), .init(y:0.8,height:0.3),
        .init(feather:-0.001), .init(feather:0.501),
        .init(x:.nan), .init(y:.infinity), .init(width:.infinity),
        .init(height:.nan), .init(feather:.nan)
    ]
    for mask in invalid { #expect(!mask.isValid) }
}

@Test func clipMasksRoundTripAndLegacyProjectsMigrateWithoutMasks() throws {
    let mask=ClipMask(shape:.ellipse,x:0.1,y:0.2,width:0.8,height:0.6,feather:0.04,inverted:true)
    let clip=Clip(duration:.init(value:4,timescale:1),title:.init(text:"Masked"),mask:mask)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    #expect(ProjectDocument.currentVersion>=14)
    #expect(try ProjectDocument.decode(document.encoded())==document)
    var legacy=document;legacy.sequence.tracks[0].clips[0].mask=nil
    var json=try #require(JSONSerialization.jsonObject(with:legacy.encoded()) as? [String:Any])
    json["version"]=13
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.version==ProjectDocument.currentVersion && migrated.sequence.tracks[0].clips[0].mask==nil)
    #expect(migrated.sequence.tracks[0].clips[0].title==clip.title)
    let future=ProjectDocument.currentVersion+1
    json["version"]=future
    #expect(throws:DocumentError.unsupportedVersion(future)) {
        try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    }
}

@Test func clipMasksRejectAudioAdjustmentAndInvalidDocumentState() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/masked-source.mov"),kind:.video,duration:.init(value:4,timescale:1))
    let clip=Clip(assetID:asset.id,duration:asset.duration,mask:.init())
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Picture",kind:.video,clips:[clip])]),assets:[asset])
    try document.validate()
    for kind in [TrackKind.audio,.adjustment] {
        var invalid=document;invalid.sequence.tracks[0].kind=kind
        #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    }
    var sound=document;sound.assets[0].kind = .audio
    #expect(throws:DocumentError.invalidTiming){try sound.validate()}
    var invalid=document;invalid.sequence.tracks[0].clips[0].mask?.feather = .infinity
    #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    var missing=document;missing.sequence.tracks[0].clips[0].assetID=nil
    #expect(throws:DocumentError.invalidTiming){try missing.validate()}
    var image=document;image.assets[0].kind = .image;image.sequence.tracks[0].kind = .image
    try image.validate()
    let shape=Clip(duration:asset.duration,graphic:.shape(.init(kind:.ellipse)),mask:.init())
    try ProjectDocument(sequence:.init(tracks:[.init(name:"Shape",kind:.shape,clips:[shape])])).validate()
}

@MainActor @Test func clipMasksSurviveSplitTrimRetimeAndIndependentTrackCopies() throws {
    let mask=ClipMask(shape:.ellipse,x:0.1,y:0.2,width:0.6,height:0.5,feather:0.03,inverted:true)
    let clip=Clip(duration:.init(value:4,timescale:1),title:.init(text:"Masked"),mask:mask)
    let track=Track(name:"Title",kind:.title,clips:[clip])
    let document=ProjectDocument(sequence:.init(tracks:[track]))
    let editor=ProjectEditor(document:document)
    try editor.perform(.split(clipID:clip.id,at:.init(value:2,timescale:1)))
    #expect(editor.document.sequence.tracks[0].clips.count==2)
    #expect(editor.document.sequence.tracks[0].clips.allSatisfy{$0.mask==mask})
    editor.undo();#expect(editor.document==document)
    try editor.perform(.trim(clipID:clip.id,start:.init(value:1,timescale:1),end:clip.end))
    try editor.perform(.retime(clipID:clip.id,speed:2,preservesPitch:true))
    #expect(editor.document.sequence.tracks[0].clips[0].mask==mask)
    editor.undo();editor.undo();#expect(editor.document==document)
    var copied=try TrackDuplication.duplicating(trackID:track.id,in:document)
    #expect(copied.sequence.tracks[1].clips[0].mask==mask)
    copied.sequence.tracks[1].clips[0].mask?.x=0.2
    #expect(copied.sequence.tracks[0].clips[0].mask==mask)
}
