import Testing
import AppKit
import SwiftUI
import LifeCore
@testable import LifeEditor

@MainActor @Test func maskControlsSaveUndoRejectInvalidAndRespectLocks()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Mask"))
    let initial=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    store.replace(initial);store.selection=clip.id
    store.setSelectedMask(.init(shape:.ellipse,feather:0.1))
    let masked=store.document
    #expect(store.selectedClip?.mask?.shape == .ellipse)
    #expect(try ProjectDocument.decode(masked.encoded())==masked)
    store.undo();#expect(store.document==initial);store.redo();#expect(store.document==masked)
    store.setSelectedMask(.init(x:0.9,width:0.5));#expect(store.document==masked)
    store.toggleMaskEditing();#expect(store.editingMask)
    store.setSelectedMask(nil);#expect(store.selectedClip?.mask==nil && !store.editingMask)
    store.undo()
    var locked=store.document;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    store.setSelectedMask(nil);store.toggleMaskEditing();#expect(store.document==locked && !store.editingMask)
    store.selection=nil;#expect(!store.editingMask)
}

@MainActor @Test func maskHandleCommitIsAtomicAndRejectsStaleProjectSelectionAndClock() {
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Mask"),mask:.init())
    let initial=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    store.replace(initial);store.selection=clip.id;store.toggleMaskEditing()
    let changed=MaskHandleGeometry.changing(clip.mask!,dx:0.1,dy:0.2,corner:nil)
    store.commitMask(changed,clipID:UUID(),baseline:initial,time:.zero);#expect(store.document==initial)
    store.commitMask(changed,clipID:clip.id,baseline:initial,time:.init(value:1,timescale:1));#expect(store.document==initial)
    var stale=initial;stale.name="Old"
    store.commitMask(changed,clipID:clip.id,baseline:stale,time:.zero);#expect(store.document==initial)
    store.commitMask(changed,clipID:clip.id,baseline:initial,time:.zero)
    #expect(store.selectedClip?.mask==changed)
    store.undo();#expect(store.document==initial)
}

@Test func maskHandleGeometryKeepsOppositeCornerAndInvertsViewerTransform() {
    let mask=ClipMask()
    let moved=MaskHandleGeometry.changing(mask,dx:100,dy:-100,corner:nil)
    #expect(moved.x==0.5 && moved.y==0 && moved.width==0.5)
    let resized=MaskHandleGeometry.changing(mask,dx:-0.1,dy:-0.2,corner:0)
    #expect(abs(resized.x-0.15)<1e-10 && abs(resized.y-0.05)<1e-10)
    #expect(abs(resized.x+resized.width-0.75)<1e-10 && abs(resized.y+resized.height-0.75)<1e-10)
    for corner in 0..<4 {
        #expect(MaskHandleGeometry.changing(mask,dx:10,dy:-10,corner:corner).isValid)
    }
    let canvas=CGSize(width:400,height:200),origin=CGPoint(x:20,y:30)
    let visual=VisualTransform(x:0.3,y:0.6,scaleX:1.5,scaleY:0.7,rotationDegrees:37,flipHorizontal:true)
    let transform=DrawingPreviewGeometry.transform(visual,canvas:canvas,origin:origin)
    let start=CGPoint(x:100,y:50).applying(transform),end=CGPoint(x:140,y:10).applying(transform)
    let delta=MaskHandleGeometry.delta(from:start,to:end,visual:visual,canvas:canvas,origin:origin)
    #expect(abs(delta.width-0.1)<1e-10 && abs(delta.height+0.2)<1e-10)
}

@MainActor @Test func maskControlsFitCompactInspectorAndRejectAudio() {
    _=NSApplication.shared
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Mask"),mask:.init())
    store.replace(ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));store.selection=clip.id
    let host=NSHostingView(rootView:MaskControls(store:store,expanded:true).frame(width:228));host.frame=NSRect(x:0,y:0,width:228,height:300);host.layoutSubtreeIfNeeded()
    #expect(host.fittingSize.width<=228)
    let audio=Clip(duration:.init(value:1,timescale:1))
    store.replace(ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[audio])])));store.selection=audio.id
    #expect(!store.selectedAcceptsMask);let baseline=store.document
    store.setSelectedMask(.init());#expect(store.document==baseline)
}

@MainActor @Test func maskedVideoDetachesUnmaskedAudioAndPreservesPictureMask()throws {
    let store=EditorStore(),asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/life-mask-camera.mov"),kind:.video,duration:.init(value:2,timescale:1))
    let clip=Clip(assetID:asset.id,duration:.init(value:2,timescale:1),mask:.init(shape:.ellipse,feather:0.1))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Camera",kind:.video,clips:[clip])]),assets:[asset])
    store.replace(original);store.selection=clip.id;store.detachAudio()
    #expect(store.document.sequence.tracks.count==2)
    #expect(store.document.sequence.tracks[0].clips[0].mask==clip.mask)
    #expect(store.document.sequence.tracks[1].kind == .audio && store.document.sequence.tracks[1].clips[0].mask==nil)
    #expect(store.document.sequence.tracks[0].clips[0].audioEnabled==false)
    try store.document.validate()
    store.undo();#expect(store.document==original)
}
