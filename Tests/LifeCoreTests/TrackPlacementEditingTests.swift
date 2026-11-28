import Foundation
import Testing
import LifeCore

@MainActor @Test func crossTrackPlacementPreservesIdentitySourceMarkersAndExactUndo()throws {
    let clip=Clip(start:.init(value:1,timescale:1),duration:.init(value:2,timescale:1),sourceStart:.init(value:3,timescale:1))
    let source=Track(name:"A",kind:.audio,clips:[clip]),target=Track(name:"B",kind:.audio)
    let marker=Marker(time:.init(value:4,timescale:1),name:"Source",clipID:clip.id)
    let original=ProjectDocument(sequence:.init(tracks:[source,target],markers:[marker]))
    let candidate=try TrackPlacementEditing.moving(clipID:clip.id,to:target.id,at:.init(value:96001,timescale:48000),in:original)
    #expect(candidate.sequence.tracks[0].clips.isEmpty)
    let moved=try #require(candidate.sequence.tracks[1].clips.first)
    #expect(moved.id==clip.id && moved.sourceStart==clip.sourceStart && moved.duration==clip.duration)
    #expect(moved.start==RationalTime(value:96001,timescale:48000))
    #expect(candidate.sequence.markers==[marker]);#expect(try ProjectDocument.decode(candidate.encoded())==candidate)
    let editor=ProjectEditor(document:original);try editor.perform(.replace(candidate));editor.undo();#expect(editor.document==original)
}

@Test func crossTrackPlacementRejectsOccupiedLockedIncompatibleAndAmbiguousRelationships()throws {
    let clip=Clip(duration:.init(value:2,timescale:1)),source=Track(name:"A",kind:.audio),target=Track(name:"B",kind:.audio)
    var original=ProjectDocument(sequence:.init(tracks:[source,target]));original.sequence.tracks[0].clips=[clip]
    var occupied=original;occupied.sequence.tracks[1].clips=[Clip(start:.init(value:1,timescale:1),duration:.init(value:2,timescale:1))]
    #expect(throws:DocumentError.overlap){try TrackPlacementEditing.moving(clipID:clip.id,to:target.id,at:.zero,in:occupied)}
    var locked=original;locked.sequence.tracks[1].isLocked=true
    #expect(throws:DocumentError.lockedTrack){try TrackPlacementEditing.moving(clipID:clip.id,to:target.id,at:.zero,in:locked)}
    var different=original;different.sequence.tracks[1].kind = .video
    #expect(throws:TrackPlacementError.incompatible){try TrackPlacementEditing.moving(clipID:clip.id,to:target.id,at:.zero,in:different)}
    var grouped=original;grouped.sequence.tracks[0].clips[0].groupID=UUID()
    #expect(throws:TrackPlacementError.relationships){try TrackPlacementEditing.moving(clipID:clip.id,to:target.id,at:.zero,in:grouped)}
    #expect(original.sequence.tracks[0].clips==[clip])
}
