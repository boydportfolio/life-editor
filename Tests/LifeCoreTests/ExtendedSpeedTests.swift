import Foundation
import Testing
@testable import LifeCore

@MainActor @Test func extendedConstantSpeedPreservesSourceAutomationMarkersAndRoundTrip()throws {
    let second=RationalTime(value:1,timescale:1)
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/extended.wav"),kind:.audio,duration:second)
    let clip=Clip(assetID:asset.id,duration:second,volume:.init(points:[.init(time:.init(value:1,timescale:2),value:0.5)]))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[clip])],markers:[.init(time:.init(value:1,timescale:2),name:"Middle",clipID:clip.id)]),assets:[asset])
    for rate in [0.1,16.0,1.234567] {
        let editor=ProjectEditor(document:original)
        try editor.perform(.retime(clipID:clip.id,speed:rate,preservesPitch:false))
        let changed=editor.document.sequence.tracks[0].clips[0]
        #expect(changed.speed == rate)
        #expect(try changed.checkedSourceTime(at:changed.end) == second)
        #expect(abs(changed.volume.points[0].time.seconds*rate-0.5)<0.0000001)
        let range=try #require(MarkerResolver.sequenceRange(original.sequence.markers[0],in:editor.document))
        #expect(abs(range.start.seconds*rate-0.5)<0.0000001)
        #expect(try ProjectDocument.decode(editor.document.encoded()) == editor.document)
        editor.undo();#expect(editor.document == original)
        editor.redo();#expect(editor.document.sequence.tracks[0].clips[0] == changed)
    }
    let editor=ProjectEditor(document:original)
    for bad in [0.099999,16.000001,Double.nan,Double.infinity] {
        #expect(throws:DocumentError.invalidTiming){try editor.perform(.retime(clipID:clip.id,speed:bad,preservesPitch:true))}
    }
}
