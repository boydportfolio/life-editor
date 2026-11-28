import Foundation
import Testing
@testable import LifeCore

@Test func mediaLibraryMetadataRoundTripsWithoutChangingTimelineAndLegacyDefaults() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library.mov"),kind:.video,duration:.init(value:10,timescale:1))
    let bin=MediaLibrary.Bin(name:"Performance")
    let library=MediaLibrary(bins:[bin],entries:[.init(assetID:asset.id,name:"Camera 1",binID:bin.id,isFavorite:true,sourceIn:.init(value:1,timescale:1),sourceOut:.init(value:4,timescale:1),width:1920,height:1080,frameRate:30)])
    let document=ProjectDocument(assets:[asset],library:library)
    #expect(try ProjectDocument.decode(document.encoded())==document)
    #expect(document.sequence.tracks.isEmpty)
    #expect(library.displayName(for:asset)=="Camera 1")
    let legacy=ProjectDocument(assets:[asset])
    #expect(try ProjectDocument.decode(legacy.encoded()).library==nil)
    var json=try #require(JSONSerialization.jsonObject(with:document.encoded()) as? [String:Any])
    json.removeValue(forKey:"library");json["version"]=1
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.library==nil && migrated.assets==[asset])
}

@Test func mediaLibraryPlacementPreservesSourceRangeAndRejectsCollisionsAndMulticam() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library.wav"),kind:.audio,duration:.init(value:10,timescale:1))
    let track=Track(name:"Music",kind:.audio)
    let document=ProjectDocument(sequence:.init(tracks:[track]),assets:[asset])
    let inserted=try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.init(value:2,timescale:1),sourceOut:.init(value:5,timescale:1),at:.init(value:1,timescale:48000),trackID:track.id,in:document)
    let clip=try #require(inserted.document.sequence.tracks[0].clips.first)
    #expect(clip.sourceStart == .init(value:2,timescale:1) && clip.duration == .init(value:3,timescale:1))
    #expect(clip.start == .init(value:1,timescale:48000))
    #expect(clip.assetID==asset.id && inserted.document.assets==document.assets)
    #expect(throws:DocumentError.overlap){try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:.init(value:2,timescale:1),at:.zero,trackID:track.id,in:inserted.document)}
    var locked=document;locked.sequence.tracks[0].isLocked=true
    #expect(throws:DocumentError.lockedTrack){try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:.init(value:2,timescale:1),at:.zero,trackID:track.id,in:locked)}
    var multicam=document;multicam.sequence.multicamGroups=[.init(angleAssetIDs:[],masterAudioAssetID:asset.id)]
    #expect(throws:MediaLibraryError.multicamMember){try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration,at:.zero,in:multicam)}
}

@Test func mediaLibraryVisualPlacementFitsSelectedSourceAndUsesProjectFrames() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-ntsc.mov"),kind:.video,duration:.init(value:1000,timescale:1001))
    let document=ProjectDocument(sequence:.init(settings:.init(frameRate:.init(numerator:30000,denominator:1001))),assets:[asset])
    let result=try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration,at:.init(value:1,timescale:100),in:document)
    let clip=try #require(result.document.sequence.tracks.first?.clips.first)
    #expect(clip.start == .zero)
    #expect(clip.duration<=asset.duration)
    #expect(clip.duration == .init(value:29029,timescale:30000))
    #expect(throws:MediaLibraryError.invalidRange){try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:.init(value:1,timescale:100000),at:.zero,in:document)}
    let wrong=Track(name:"Audio",kind:.audio)
    var wrongDocument=document;wrongDocument.sequence.tracks=[wrong]
    #expect(throws:MediaLibraryError.incompatibleTrack){try MediaLibraryEditing.placing(assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration,at:.zero,trackID:wrong.id,in:wrongDocument)}
}

@Test func mediaLibraryRejectsBrokenOrganizationAndMalformedDrops() throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library.png"),kind:.image,duration:.init(value:5,timescale:1))
    var document=ProjectDocument(assets:[asset],library:.init(entries:[.init(assetID:asset.id,binID:UUID())]))
    #expect(throws:MediaLibraryError.invalidEntry){try document.validate()}
    document.library = .init(entries:[.init(assetID:asset.id,sourceIn:.init(value:1,timescale:1))])
    #expect(throws:MediaLibraryError.invalidRange){try document.validate()}
    let payload=MediaLibraryDrag(projectID:document.id,assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration)
    #expect(try MediaLibraryDrag.decode(#require(payload.string))==payload)
    #expect(throws:(any Error).self){try MediaLibraryDrag.decode("life.media:{}")}
    #expect(throws:(any Error).self){try MediaLibraryDrag.decode("life.media:"+String(repeating:"a",count:5000))}
}
