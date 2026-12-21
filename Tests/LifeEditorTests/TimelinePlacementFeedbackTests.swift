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

@MainActor @Test func timelineClickAndSmallPointerMotionPreserveSubframeClipPosition() throws {
    _ = NSApplication.shared
    let store=EditorStore()
    let clip=Clip(start:.init(value:1,timescale:100),duration:.init(value:2,timescale:1))
    let track=Track(name:"Video",kind:.video,clips:[clip])
    store.replace(ProjectDocument(sequence:.init(tracks:[track])))
    let baseline=store.document,canvas=TimelineCanvas(store:store)
    let point=NSPoint(x:canvas.x(0.5),y:50)
    canvas.drag=TimelineCanvas.Drag(clip:clip,track:track,origin:point,mode:.move,target:clip.start.seconds,baseline:baseline)
    canvas.previewClipDrag(at:NSPoint(x:point.x+1,y:point.y),bypassSnap:true)
    #expect(canvas.ghost==nil)
    let mouseUp=try #require(NSEvent.mouseEvent(with:.leftMouseUp,location:point,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,eventNumber:0,clickCount:1,pressure:0))
    canvas.mouseUp(with:mouseUp)
    #expect(store.document==baseline)
    #expect(canvas.drag==nil)
}

@MainActor @Test func timelineLinkedDragGhostsUseValidatedFramePositions() throws {
    let store=EditorStore(),link=UUID()
    let video=Clip(start:.init(value:1,timescale:1),duration:.init(value:2,timescale:1),linkID:link)
    let audio=Clip(start:video.start,duration:video.duration,linkID:link)
    let videoTrack=Track(name:"Video",kind:.video,clips:[video]),audioTrack=Track(name:"Audio",kind:.audio,clips:[audio])
    store.replace(ProjectDocument(sequence:.init(tracks:[audioTrack,videoTrack])))
    let baseline=store.document,canvas=TimelineCanvas(store:store)
    let point=NSPoint(x:canvas.x(1.5),y:50)
    canvas.drag=TimelineCanvas.Drag(clip:video,track:videoTrack,origin:point,mode:.move,target:video.start.seconds,baseline:baseline,selectedIDs:[video.id])
    canvas.previewClipDrag(at:NSPoint(x:point.x+store.pixelsPerSecond*0.481,y:point.y),bypassSnap:true)
    let candidate=try #require(canvas.drag?.candidate)
    let clips=candidate.sequence.tracks.flatMap(\.clips)
    let visualStart=try #require(clips.first(where:{$0.id==video.id})).start
    let audioStart=try #require(clips.first(where:{$0.id==audio.id})).start
    #expect(visualStart==audioStart)
    #expect(visualStart==store.time(1.481))
    #expect(canvas.ghost?.minX==CGFloat(canvas.x(visualStart.seconds)))
    #expect(canvas.relatedClipGhosts.map(\.minX)==[CGFloat(canvas.x(audioStart.seconds))])
    #expect(store.document==baseline)
}

@MainActor @Test func timelineShortClipKeepsADragHandleInItsCenter() {
    let box=NSRect(x:100,y:40,width:8,height:40)
    #expect(TimelineCanvas.clipDragMode(at:box.minX+1,in:box) == .left)
    #expect(TimelineCanvas.clipDragMode(at:box.midX,in:box) == .move)
    #expect(TimelineCanvas.clipDragMode(at:box.maxX-1,in:box) == .right)
}
