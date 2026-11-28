import Foundation
import Testing
import LifeCore

@Test func isolatedSpeechAudioRetainsDerivedDependenciesAndIgnoresMasterMuteSoloAndClipGain()throws {
    let original=MediaAsset(url:URL(fileURLWithPath:"/tmp/original.wav"),kind:.audio,duration:.init(value:2,timescale:1))
    let prepared=MediaAsset(url:original.url,kind:.audio,duration:original.duration,preparedURL:URL(fileURLWithPath:"/tmp/prepared.wav"),derivation:.init(sourceAssetID:original.id,sourceStart:.zero,sourceDuration:original.duration,operation:.reverse))
    let source=Clip(assetID:prepared.id,duration:prepared.duration,volume:.init(baseValue:0),audio:.init(gainDB:-60))
    var project=ProjectDocument(sequence:.init(tracks:[.init(name:"Muted",kind:.audio,clips:[source],isMuted:true)]),assets:[original,prepared])
    project.sequence.settings.masterGainDB = -60
    let isolated=try AudioSourceIsolation.document(assetID:prepared.id,start:.init(value:1,timescale:2),duration:.init(value:1,timescale:1),in:project)
    #expect(isolated.sequence.settings.masterGainDB==nil)
    #expect(isolated.assets==project.assets)
    let clip=try #require(isolated.sequence.tracks.first?.clips.first)
    #expect(clip.volume.baseValue==1 && clip.audio==nil && clip.start == .zero)
    #expect(clip.sourceStart==RationalTime(value:1,timescale:2))
    #expect(!isolated.sequence.tracks[0].isMuted)
    #expect(project.sequence.settings.masterGainDB == -60 && project.sequence.tracks[0].isMuted)
}
