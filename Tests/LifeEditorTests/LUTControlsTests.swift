import Foundation
import Testing
import AppKit
import SwiftUI
import LifeCore
@testable import LifeEditor

private func editorLUT()throws->CubeLUT {
    try CubeLUT.parse(Data("LUT_3D_SIZE 2\n0 0 0\n1 0 0\n0 1 0\n1 1 0\n0 0 1\n1 0 1\n0 1 1\n1 1 1\n".utf8),fallbackName:"My look")
}
@MainActor @Test func lutImportReplaceStrengthBypassRemoveAndUndoPreserveOtherEffects()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:3,timescale:1),title:.init(text:"Look"),effects:[NativeEffectRegistry.make("life.adjust.brightness")])
    store.replace(.init(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));store.selection=clip.id
    let before=store.document,lut=try editorLUT()
    #expect(store.applyLUT(lut,to:clip.id,baseline:before))
    let added=store.document,effect=try #require(store.selectedClip?.effects?.last)
    #expect(effect.cubeLUT==lut);#expect(store.selectedClip?.effects?.first?.stableID=="life.adjust.brightness")
    store.undo();#expect(store.document==before);store.redo();#expect(store.document==added)
    store.beginGesture();store.setLUTStrength(0.2,effectID:effect.id);store.setLUTStrength(0.4,effectID:effect.id);store.endGesture()
    store.undo();#expect(store.document==added)
    store.toggleLUT(effect.id);#expect(store.selectedClip?.effects?.last?.isEnabled==false);store.undo()
    #expect(store.applyLUT(lut,to:clip.id,replacing:effect.id,baseline:store.document))
    #expect(store.selectedClip?.effects?.last?.id==effect.id)
    store.removeLUT(effect.id);#expect(store.selectedClip?.effects?.count==1);store.undo();#expect(store.document==added)
    store.document.sequence.tracks[0].isLocked=true
    let locked=store.document
    #expect(!store.applyLUT(lut,to:clip.id,baseline:locked));store.removeLUT(effect.id);#expect(store.document==locked)
}

@MainActor @Test func lutImportRejectsStaleSelectionAndClipboardProtectsSchema()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:3,timescale:1),title:.init(text:"Look"))
    store.replace(.init(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));store.selection=clip.id
    let baseline=store.document,lut=try editorLUT()
    store.editSelected{$0.name="Changed"}
    #expect(!store.applyLUT(lut,to:clip.id,baseline:baseline))
    #expect(store.applyLUT(lut,to:clip.id,baseline:store.document))
    let board=NSPasteboard.withUniqueName();defer{board.releaseGlobally()}
    store.copyEffectSettings(to:board)
    let data=try #require(board.data(forType:EditorStore.effectSettingsPasteboardType))
    let original=store.document
    store.pasteEffectSettings(from:board)
    #expect(store.selectedClip?.effects?.last?.cubeLUT==lut)
    #expect(store.selectedClip?.effects?.last?.id != original.sequence.tracks[0].clips[0].effects?.last?.id)
    var json=try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    json["projectVersion"]=ProjectDocument.currentVersion+1
    board.clearContents();board.setData(try JSONSerialization.data(withJSONObject:json),forType:EditorStore.effectSettingsPasteboardType)
    let before=store.document;store.pasteEffectSettings(from:board);#expect(store.document==before)
    // An invalid modern payload must not fall back to an apparently valid legacy one.
    board.setData(Data("{\"version\":1,\"effects\":[]}".utf8),forType:.init("org.lifeeditor.effect-settings"))
    store.pasteEffectSettings(from:board);#expect(store.document==before)
    board.clearContents();board.setData(Data("{\"version\":1,\"effects\":[]}".utf8),forType:.init("org.lifeeditor.effect-settings"))
    store.pasteEffectSettings(from:board);#expect(store.selectedClip?.effects?.isEmpty==true)
}

@MainActor @Test func lutToolIsSearchableAndFitsNarrowInspector()throws {
    _=NSApplication.shared
    let store=EditorStore(),clip=Clip(duration:.init(value:3,timescale:1),title:.init(text:"Look"))
    store.replace(.init(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));store.selection=clip.id
    #expect(ClipTool.luts.matches("cube import"));#expect(ClipTool.luts.isAvailable(in:store))
    #expect(store.applyLUT(try editorLUT(),to:clip.id,baseline:store.document))
    let host=NSHostingView(rootView:LUTControls(store:store).frame(width:228))
    host.frame = .init(x:0,y:0,width:228,height:700);host.layoutSubtreeIfNeeded()
    #expect(host.fittingSize.width<=228);#expect(host.fittingSize.height<700)
}

@MainActor @Test func maximumCubeCopiesAndOversizedCopyPreservesExistingClipboard()throws {
    let text="LUT_3D_SIZE 65\n"+String(repeating:"0 0 0\n",count:65*65*65)
    let lut=try CubeLUT.parse(Data(text.utf8),fallbackName:"65-point look")
    let store=EditorStore(),clip=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Look"))
    store.replace(.init(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));store.selection=clip.id
    #expect(store.applyLUT(lut,to:clip.id,baseline:store.document))
    let board=NSPasteboard.withUniqueName();defer{board.releaseGlobally()}
    store.copyEffectSettings(to:board)
    let data=try #require(board.data(forType:EditorStore.effectSettingsPasteboardType))
    #expect(data.count>1_048_576 && data.count<8*1024*1024)
    store.pasteEffectSettings(from:board)
    #expect(store.selectedClip?.effects?.first?.cubeLUT==lut)
    #expect(store.applyLUT(lut,to:clip.id,baseline:store.document))
    board.clearContents();board.setString("Keep this clipboard",forType:.string)
    store.copyEffectSettings(to:board)
    #expect(board.string(forType:.string)=="Keep this clipboard")
    #expect(board.data(forType:EditorStore.effectSettingsPasteboardType)==nil)
}

@MainActor @Test func lutClipClipboardPreservesEmbeddedDataAndSupportsStrengthAnimation()throws {
    let source=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Look"))
    source.replace(.init(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));source.selection=clip.id
    let lut=try editorLUT()
    #expect(source.applyLUT(lut,to:clip.id,baseline:source.document))
    let effect=try #require(source.selectedClip?.effects?.first)
    #expect(source.propertyAnimationChoices.contains{$0.property == .effectStrength && $0.effectID == effect.id})
    let board=NSPasteboard.withUniqueName();defer{board.releaseGlobally()}
    #expect(source.copySelection(to:board))
    let target=EditorStore(),baseline=target.document
    target.pasteSelection(from:board)
    let pasted=try #require(target.document.sequence.tracks.first?.clips.first)
    #expect(pasted.id != clip.id);#expect(pasted.effects?.first?.cubeLUT==lut)
    try target.document.validate()
    target.undo();#expect(target.document==baseline)
}
