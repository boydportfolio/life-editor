import AppKit
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func crossTrackDragCandidateUsesTargetRowWithoutChangingBaseline()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:1,timescale:1)),source=Track(name:"A",kind:.video),target=Track(name:"B",kind:.video)
    var baseline=ProjectDocument(sequence:.init(tracks:[source,target]));baseline.sequence.tracks[0].clips=[clip]
    store.replace(baseline);store.selection=clip.id
    let canvas=TimelineCanvas(store:store)
    var drag=TimelineCanvas.Drag(clip:clip,track:baseline.sequence.tracks[0],origin:.zero,mode:.move,target:2,baseline:baseline,selectedIDs:[clip.id],targetTrackID:target.id)
    let candidate=try canvas.proposeClipDrag(drag)
    #expect(candidate.sequence.tracks[0].clips.isEmpty && candidate.sequence.tracks[1].clips.first?.id==clip.id)
    #expect(store.document==baseline)
    var newer=baseline;newer.sequence.tracks[1].name="Changed";store.replace(newer)
    #expect(throws:(any Error).self){try canvas.proposeClipDrag(drag)}
    store.undo();drag.selectedIDs.insert(UUID())
    #expect(throws:TrackPlacementError.relationships){try canvas.proposeClipDrag(drag)}
}

@MainActor @Test func frameAndSampleNudgingRemainExactAndRejectVisualRelationships()throws {
    let store=EditorStore(),rate=FrameRate(numerator:30000,denominator:1001)
    let clip=Clip(start:.init(value:1,timescale:1),duration:.init(value:1,timescale:1)),original=ProjectDocument(sequence:.init(settings:.init(frameRate:rate),tracks:[.init(name:"Audio",kind:.audio,clips:[Clip(start:.init(value:1,timescale:1),duration:.init(value:1,timescale:1))])]))
    store.replace(original);store.selection=original.sequence.tracks[0].clips[0].id
    store.nudgeSelectedClips(1,sample:true)
    #expect(store.selectedClip?.start==RationalTime(value:48001,timescale:48000))
    store.undo();#expect(store.document==original)
    store.nudgeSelectedClips(1)
    #expect(store.selectedClip?.start==RationalTime(value:1,timescale:1)+rate.frameDuration)
    store.undo()
    let link=UUID();var audio=original.sequence.tracks[0].clips[0];audio.linkID=link
    var video=clip;video.linkID=link
    let linked=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[audio]),.init(name:"Video",kind:.video,clips:[video])]))
    store.replace(linked);store.selection=audio.id;store.nudgeSelectedClips(1,sample:true)
    #expect(store.document==linked)
}
