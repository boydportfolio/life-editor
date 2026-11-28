import Testing
import AppKit
import LifeCore
@testable import LifeEditor

@MainActor @Test func timelineClipGhostRejectsCollisionsAndStaleReleaseWithoutMutation() throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1)),neighbor=Clip(start:.init(value:4,timescale:1),duration:.init(value:2,timescale:1))
    let track=Track(name:"Video",kind:.video,clips:[clip,neighbor])
    store.replace(ProjectDocument(sequence:.init(tracks:[track])))
    let baseline=store.document,canvas=TimelineCanvas(store:store)
    store.selection=clip.id
    var drag=TimelineCanvas.Drag(clip:clip,track:track,origin:.zero,mode:.move,target:1,baseline:baseline,selectedIDs:[clip.id])
    let candidate=try canvas.proposeClipDrag(drag)
    #expect(candidate.sequence.tracks[0].clips[0].start == RationalTime(value:1,timescale:1))
    #expect(store.document==baseline)
    drag.target=3
    #expect(throws:DocumentError.overlap){try canvas.proposeClipDrag(drag)}
    #expect(store.document==baseline)
    drag.target=1
    var newer=baseline;newer.sequence.tracks[0].name="Renamed";store.replace(newer)
    #expect(throws:(any Error).self){try canvas.proposeClipDrag(drag)}
    #expect(store.document==newer)
}

@MainActor @Test func timelineClipEscapeCancelsOrdinaryDragAndTrimPreviewChecksSource() throws {
    _ = NSApplication.shared
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/source.wav"),kind:.audio,duration:.init(value:4,timescale:1))
    let clip=Clip(assetID:asset.id,duration:.init(value:2,timescale:1),sourceStart:.init(value:1,timescale:1))
    let track=Track(name:"Audio",kind:.audio,clips:[clip]),store=EditorStore()
    store.replace(ProjectDocument(sequence:.init(tracks:[track]),assets:[asset]));store.selection=clip.id
    let canvas=TimelineCanvas(store:store),baseline=store.document
    let drag=TimelineCanvas.Drag(clip:clip,track:track,origin:.zero,mode:.right,target:4,baseline:baseline)
    #expect(throws:DocumentError.sourceBoundary){try canvas.proposeClipDrag(drag)}
    canvas.drag=drag;canvas.ghost=NSRect(x:140,y:40,width:100,height:40);canvas.snapX=300
    let escape=try #require(NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:"\u{1b}",charactersIgnoringModifiers:"\u{1b}",isARepeat:false,keyCode:53))
    canvas.keyDown(with:escape)
    #expect(canvas.drag==nil && canvas.ghost==nil && canvas.snapX==nil)
    #expect(store.document==baseline)
}

@MainActor @Test func timelineLibraryDropUsesValidatedSourceRangeAndRejectsForeignOrHeaderDrops() throws {
    _ = NSApplication.shared
    let store=EditorStore(),asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library.wav"),kind:.audio,duration:.init(value:4,timescale:1))
    let track=Track(name:"Audio",kind:.audio)
    store.replace(ProjectDocument(sequence:.init(tracks:[track]),assets:[asset]));store.snapping=false
    let payload=try #require(store.libraryDrag(for:asset.id)),canvas=TimelineCanvas(store:store)
    canvas.frame=NSRect(x:0,y:0,width:1000,height:300)
    let point=NSPoint(x:canvas.x(1),y:50),baseline=store.document
    let proposal=try canvas.libraryDropTarget(payload,at:point)
    #expect(proposal.time == RationalTime(value:1,timescale:1));#expect(proposal.trackID==track.id)
    #expect(store.document==baseline)
    #expect(!canvas.performLibraryDrop(payload,at:NSPoint(x:20,y:50)))
    #expect(canvas.performLibraryDrop(payload,at:point))
    #expect(store.document.sequence.tracks[0].clips.count==1)
    #expect(!canvas.performLibraryDrop(payload,at:point)) // No silent overwrite.
    store.undo();#expect(store.document==baseline)
    let foreign=MediaLibraryDrag(projectID:UUID(),assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration)
    #expect(throws:(any Error).self){try canvas.libraryDropTarget(try #require(foreign.string),at:point)}
}
