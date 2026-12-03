import Testing
import Foundation
import AppKit
import LifeCore
@testable import LifeEditor

@MainActor @Test func compositingClipboardPreservesMasksKeysAndRejectsFutureOrMissingSchema()throws {
    let source=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Composited"),mask:.init(shape:.ellipse,feather:0.1,inverted:true),chromaKey:.init(color:.custom,spill:0.7,customColor:.init(red:0.7,green:0.1,blue:0.8)))
    source.replace(ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip],blendMode:.screen)])));source.selection=clip.id
    let board=NSPasteboard(name:.init(UUID().uuidString));defer{board.releaseGlobally()}
    #expect(source.copySelection(to:board))
    #expect(board.data(forType:.init("org.lifeeditor.clips"))==nil) // Legacy builds cannot silently strip new semantics.
    let data=try #require(board.data(forType:EditorStore.clipClipboardType))
    var json=try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    #expect(json["projectVersion"] as? Int==ProjectDocument.currentVersion)
    let target=EditorStore(),baseline=target.document
    for version in [ProjectDocument.currentVersion+1,0,-1] {
        json["projectVersion"]=version;board.setData(try JSONSerialization.data(withJSONObject:json),forType:EditorStore.clipClipboardType)
        target.pasteSelection(from:board);#expect(target.document==baseline)
    }
    json.removeValue(forKey:"projectVersion")
    board.setData(try JSONSerialization.data(withJSONObject:json),forType:EditorStore.clipClipboardType)
    target.pasteSelection(from:board);#expect(target.document==baseline)
    board.setData(data,forType:EditorStore.clipClipboardType);target.pasteSelection(from:board)
    let pasted=try #require(target.document.sequence.tracks.first?.clips.first)
    #expect(pasted.id != clip.id && pasted.mask==clip.mask && pasted.chromaKey==clip.chromaKey)
    #expect(target.document.sequence.tracks.first?.blendMode == .screen)
    try target.document.validate();target.undo();#expect(target.document==baseline)
}

@MainActor @Test func clipClipboardAcceptsLegacyInputButDoesNotFallBackFromCorruptModernData()throws {
    let source=EditorStore(),clip=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Legacy"))
    source.replace(ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])])));source.selection=clip.id
    let board=NSPasteboard(name:.init(UUID().uuidString));defer{board.releaseGlobally()}
    #expect(source.copySelection(to:board))
    let modernData=try #require(board.data(forType:EditorStore.clipClipboardType))
    var json=try #require(JSONSerialization.jsonObject(with:modernData) as? [String:Any]);json.removeValue(forKey:"projectVersion")
    let legacy=try JSONSerialization.data(withJSONObject:json),legacyType=NSPasteboard.PasteboardType("org.lifeeditor.clips")
    board.clearContents();board.setData(legacy,forType:legacyType)
    let target=EditorStore(),baseline=target.document
    target.pasteSelection(from:board)
    #expect(target.document.sequence.tracks.first?.clips.first?.title==clip.title)
    target.undo();#expect(target.document==baseline)
    board.setData(Data("corrupt".utf8),forType:EditorStore.clipClipboardType)
    target.pasteSelection(from:board);#expect(target.document==baseline)
}
