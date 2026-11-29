import Testing
import AppKit
import SwiftUI
import LifeCore
@testable import LifeEditor

@MainActor @Test func chromaKeyControlsPersistBypassUndoAndRejectInvalidOrLockedEdits()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Key"))
    let initial=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    store.replace(initial);store.selection=clip.id;store.setSelectedChromaKey(.init(color:.blue,tolerance:0.2,softness:0.15,spill:0.3))
    let keyed=store.document
    #expect(store.selectedClip?.chromaKey?.color == .blue)
    #expect(try ProjectDocument.decode(keyed.encoded())==keyed)
    store.undo();#expect(store.document==initial);store.redo();#expect(store.document==keyed)
    var settings=store.selectedClip!.chromaKey!;settings.isEnabled=false;store.setSelectedChromaKey(settings)
    #expect(store.selectedClip?.chromaKey?.isEnabled==false && store.selectedClip?.chromaKey?.color == .blue)
    let bypass=store.document;settings.tolerance = .nan;store.setSelectedChromaKey(settings);#expect(store.document==bypass)
    var locked=bypass;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    store.setSelectedChromaKey(nil);#expect(store.document==locked)
    store.replace(bypass);store.setSelectedChromaKey(nil);#expect(store.selectedClip?.chromaKey==nil)
}

@MainActor @Test func chromaKeyControlsFitInspectorAndDetachAudioWithoutVisualProcessing()throws {
    _=NSApplication.shared
    let store=EditorStore(),asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/life-key-camera.mov"),kind:.video,duration:.init(value:2,timescale:1))
    let clip=Clip(assetID:asset.id,duration:asset.duration,mask:.init(),chromaKey:.init())
    let initial=ProjectDocument(sequence:.init(tracks:[.init(name:"Camera",kind:.video,clips:[clip])]),assets:[asset])
    store.replace(initial);store.selection=clip.id
    let host=NSHostingView(rootView:ChromaKeyControls(store:store,expanded:true).frame(width:228));host.frame=NSRect(x:0,y:0,width:228,height:300);host.layoutSubtreeIfNeeded()
    #expect(host.fittingSize.width<=228 && host.fittingSize.height<320)
    store.detachAudio()
    #expect(store.document.sequence.tracks.count==2)
    #expect(store.document.sequence.tracks[0].clips[0].chromaKey==clip.chromaKey)
    #expect(store.document.sequence.tracks[1].clips[0].chromaKey==nil && store.document.sequence.tracks[1].clips[0].mask==nil)
    try store.document.validate();store.selection=store.document.sequence.tracks[1].clips[0].id
    let baseline=store.document;store.setSelectedChromaKey(.init());#expect(store.document==baseline)
}
