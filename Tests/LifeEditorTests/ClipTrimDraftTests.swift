import Foundation
import Testing
import LifeCore
@testable import LifeEditor

private func trimTime(_ value:Int64)->RationalTime { .init(value:value,timescale:1) }

@Test func trimDraftUsesSourceHandlesAndSpeedWithoutChangingClip() {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/source.mov"),kind:.video,duration:trimTime(20))
    let clip=Clip(assetID:asset.id,start:trimTime(5),duration:trimTime(4),sourceStart:trimTime(6),speed:2)
    var draft=ClipTrimDraft(clip:clip,asset:asset,frame:1/30)
    #expect(draft.lower == 2)
    #expect(draft.upper == 12)
    draft.setStart(-100)
    draft.setEnd(100)
    #expect(draft.start == 2)
    #expect(draft.end == 12)
    #expect(clip.start == trimTime(5))
    #expect(clip.duration == trimTime(4))
}

@Test func trimDraftKeepsAtLeastOneFrameAndClampsCrossingHandles() {
    let clip=Clip(start:trimTime(3),duration:trimTime(5))
    var draft=ClipTrimDraft(clip:clip,asset:nil,frame:0.04)
    draft.setStart(100)
    #expect(abs(draft.end-draft.start-0.04)<0.000001)
    draft.setEnd(-100)
    #expect(abs(draft.end-draft.start-0.04)<0.000001)
    #expect(draft.start >= draft.lower)
    #expect(draft.end <= draft.upper)
}

@Test func trimDraftRoundsRetimedSourceLimitsInward() {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/source.mov"),kind:.video,duration:trimTime(10))
    let clip=Clip(assetID:asset.id,duration:.init(value:230,timescale:30),speed:1.3)
    var draft=ClipTrimDraft(clip:clip,asset:asset,frame:1.0/30)
    draft.setEnd(100)
    #expect(draft.end*1.3 <= 10)
    #expect(abs(draft.end*30-(draft.end*30).rounded())<0.000001)
}
