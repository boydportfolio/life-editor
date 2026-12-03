import Foundation
import Testing
@testable import LifeCore

@Test func chromaKeySettingsValidateFiniteUnitControls() {
    #expect(ChromaKeySettings().isValid)
    #expect(ChromaKeySettings(color:.blue,tolerance:0,softness:1,spill:0,isEnabled:false).isValid)
    for settings in [
        ChromaKeySettings(tolerance:-0.01), .init(tolerance:1.01),
        .init(softness:-0.01), .init(softness:1.01),
        .init(spill:-0.01), .init(spill:1.01),
        .init(tolerance:.nan), .init(softness:.infinity), .init(spill:-Double.infinity),
        .init(tolerance:.nan,isEnabled:false)
    ] { #expect(!settings.isValid) }
}

@Test func chromaKeySettingsRoundTripAndLegacyProjectsMigrateWithNeutralNil() throws {
    let settings=ChromaKeySettings(color:.blue,tolerance:0.2,softness:0.3,spill:0.7,isEnabled:false)
    let clip=Clip(duration:.init(value:4,timescale:1),title:.init(text:"Keyed"),chromaKey:settings)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    #expect(ProjectDocument.currentVersion>=15)
    #expect(try ProjectDocument.decode(document.encoded())==document)
    var legacy=document;legacy.sequence.tracks[0].clips[0].chromaKey=nil
    var json=try #require(JSONSerialization.jsonObject(with:legacy.encoded()) as? [String:Any])
    json["version"]=14
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.version==ProjectDocument.currentVersion && migrated.sequence.tracks[0].clips[0].chromaKey==nil)
    #expect(migrated.sequence.tracks[0].clips[0].title==clip.title)
    let future=ProjectDocument.currentVersion+1;json["version"]=future
    #expect(throws:DocumentError.unsupportedVersion(future)) {
        try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    }
}

@Test func chromaKeySettingsRejectUnsupportedTracksAndInvalidStoredControls() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/chroma-key-source.mov"),kind:.video,duration:.init(value:4,timescale:1))
    let clip=Clip(assetID:asset.id,duration:asset.duration,chromaKey:.init())
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Picture",kind:.video,clips:[clip])]),assets:[asset])
    try document.validate()
    for kind in [TrackKind.audio,.adjustment] {
        var invalid=document;invalid.sequence.tracks[0].kind=kind
        #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    }
    var audioOnly=document;audioOnly.assets[0].kind = .audio
    #expect(throws:DocumentError.invalidTiming){try audioOnly.validate()}
    var invalid=document;invalid.sequence.tracks[0].clips[0].chromaKey?.softness = .nan
    #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    var inert=document;inert.sequence.tracks[0].clips[0].assetID=nil
    #expect(throws:DocumentError.invalidTiming){try inert.validate()}
    var image=document;image.assets[0].kind = .image;image.sequence.tracks[0].kind = .image
    try image.validate()
}

@MainActor @Test func chromaKeySettingsSurviveSplitTrimRetimeAndIndependentTrackCopies() throws {
    let settings=ChromaKeySettings(color:.blue,tolerance:0.24,softness:0.11,spill:0.6)
    let clip=Clip(duration:.init(value:4,timescale:1),title:.init(text:"Keyed"),chromaKey:settings)
    let track=Track(name:"Title",kind:.title,clips:[clip])
    let document=ProjectDocument(sequence:.init(tracks:[track]))
    let editor=ProjectEditor(document:document)
    try editor.perform(.split(clipID:clip.id,at:.init(value:2,timescale:1)))
    #expect(editor.document.sequence.tracks[0].clips.count==2)
    #expect(editor.document.sequence.tracks[0].clips.allSatisfy{$0.chromaKey==settings})
    editor.undo();#expect(editor.document==document)
    try editor.perform(.trim(clipID:clip.id,start:.init(value:1,timescale:1),end:clip.end))
    try editor.perform(.retime(clipID:clip.id,speed:2,preservesPitch:true))
    #expect(editor.document.sequence.tracks[0].clips[0].chromaKey==settings)
    editor.undo();editor.undo();#expect(editor.document==document)
    var copied=try TrackDuplication.duplicating(trackID:track.id,in:document)
    #expect(copied.sequence.tracks[1].clips[0].chromaKey==settings)
    copied.sequence.tracks[1].clips[0].chromaKey?.color = .green
    #expect(copied.sequence.tracks[0].clips[0].chromaKey==settings)
}

@Test func customChromaKeyValidatesSamplesAndMigratesExistingColors() throws {
    let sample=RGBAColor(red:0.7,green:0.1,blue:0.8)
    let custom=ChromaKeySettings(color:.custom,customColor:sample)
    #expect(custom.isValid)
    #expect(!ChromaKeySettings(color:.custom).isValid)
    for invalid in [RGBAColor.black,.white,.clear,.init(red:0.5,green:0.5,blue:0.5),
                    .init(red:0.01,green:0,blue:0),.init(red:1,green:0,blue:0,alpha:0.9),
                    .init(red:.nan,green:0,blue:1),.init(red:1.1,green:0,blue:1)] {
        #expect(!ChromaKeySettings.acceptsCustomColor(invalid))
        #expect(!ChromaKeySettings(color:.custom,customColor:invalid).isValid)
    }
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Custom"),chromaKey:custom)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    #expect(ProjectDocument.currentVersion>=17)
    #expect(try ProjectDocument.decode(document.encoded())==document)
    // Version 16 keys have no custom sample field and retain their exact controls.
    var old=document;old.sequence.tracks[0].clips[0].chromaKey = .init(color:.blue,spill:0.3)
    var json=try #require(JSONSerialization.jsonObject(with:old.encoded()) as? [String:Any]);json["version"]=16
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.sequence.tracks[0].clips[0].chromaKey == .init(color:.blue,spill:0.3))
}
