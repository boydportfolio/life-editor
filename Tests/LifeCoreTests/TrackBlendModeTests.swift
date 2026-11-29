import Foundation
import Testing
@testable import LifeCore

@Test func trackBlendModesRoundTripAcrossEveryVisualTrackKind() throws {
    let kinds:[TrackKind]=[.video,.image,.title,.caption,.shape,.drawing]
    #expect(TrackBlendMode.allCases.count==10)
    #expect(Set(TrackBlendMode.allCases.map(\.displayName)).count==10)
    for kind in kinds {
        for mode in TrackBlendMode.allCases {
            let track=Track(name:mode.displayName,kind:kind,blendMode:mode)
            let document=ProjectDocument(sequence:.init(tracks:[track]))
            #expect(try ProjectDocument.decode(document.encoded())==document)
        }
    }
}

@Test func trackBlendModesMigrateAbsentLegacyValuesAndRejectFutureVersions() throws {
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Legacy"))
    let track=Track(name:"Title",kind:.title,clips:[clip])
    let document=ProjectDocument(sequence:.init(tracks:[track]))
    #expect(ProjectDocument.currentVersion>=16)
    var json=try #require(JSONSerialization.jsonObject(with:document.encoded()) as? [String:Any])
    json["version"]=15
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.version==ProjectDocument.currentVersion)
    #expect(migrated.sequence.tracks[0].blendMode==nil)
    #expect((migrated.sequence.tracks[0].blendMode ?? .normal) == .normal)
    #expect(migrated.sequence.tracks[0].clips==track.clips)
    let future=ProjectDocument.currentVersion+1;json["version"]=future
    #expect(throws:DocumentError.unsupportedVersion(future)) {
        try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    }
}

@Test func trackBlendModesRejectAudioAndAdjustmentTracksEvenWhenEmptyOrNormal() throws {
    for kind in [TrackKind.audio,.adjustment] {
        let legacy=ProjectDocument(sequence:.init(tracks:[.init(name:"Legacy",kind:kind)]))
        try legacy.validate()
        for mode in TrackBlendMode.allCases {
            var invalid=legacy;invalid.sequence.tracks[0].blendMode=mode
            #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
        }
    }
}

@Test func trackBlendModesSurviveDuplicationWithIndependentSettings() throws {
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Screen"))
    let track=Track(name:"Title",kind:.title,clips:[clip],blendMode:.screen)
    let original=ProjectDocument(sequence:.init(tracks:[track]))
    var copied=try TrackDuplication.duplicating(trackID:track.id,in:original)
    #expect(copied.sequence.tracks[0]==track)
    #expect(copied.sequence.tracks[1].id != track.id)
    #expect(copied.sequence.tracks[1].blendMode == .screen)
    copied.sequence.tracks[1].blendMode = .multiply
    #expect(copied.sequence.tracks[0].blendMode == .screen)
    #expect(original.sequence.tracks[0].blendMode == .screen)
    #expect(try ProjectDocument.decode(copied.encoded())==copied)
}
