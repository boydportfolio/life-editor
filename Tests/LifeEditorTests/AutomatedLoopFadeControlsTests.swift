import Foundation
import Testing
import AppKit
import LifeCore
@testable import LifeEditor

@MainActor @Test func automatedLoopFadeRemovalIsExplicitPreservesVolumeAndUndoes()throws {
    let source=MediaAsset(url:URL(fileURLWithPath:"/tmp/loop-control.wav"),kind:.audio,duration:.init(value:2,timescale:1))
    let volume=AutomationEnvelope(baseValue:0.5,points:[.init(time:.zero,value:0.2),.init(time:.init(value:2,timescale:1),value:1)])
    let clip=Clip(assetID:source.id,duration:source.duration,volume:volume,loopFade:.init(points:[.init(time:.zero,value:0),.init(time:.init(value:1,timescale:2),value:1)]))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[clip])]),assets:[source])
    let store=EditorStore();store.replace(original);store.selection=clip.id
    store.removeSelectedLoopFade()
    let changed=store.document
    #expect(changed.sequence.tracks[0].clips[0].loopFade==nil)
    #expect(changed.sequence.tracks[0].clips[0].volume==volume)
    store.undo();#expect(store.document==original)
    store.redo();#expect(store.document==changed)
    store.undo();store.terminating=true;store.removeSelectedLoopFade();#expect(store.document==original);store.terminating=false
    store.playing=true;store.switchArmed=true;store.removeSelectedLoopFade();#expect(store.document==original)
    store.playing=false;store.switchArmed=false
    var locked=original;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    store.removeSelectedLoopFade();#expect(store.document==locked)
}

@MainActor @Test func automatedLoopFadeClipboardKeepsIndependentClocksAndRejectsFutureSchema()throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/loop-clipboard.wav"),kind:.audio,duration:.init(value:4,timescale:1))
    let volume=AutomationEnvelope(baseValue:0.7,points:[.init(time:.zero,value:0.2,interpolation:.eased),.init(time:.init(value:2,timescale:1),value:1)],evaluationOffset:.init(value:1,timescale:4))
    let fade=AutomationEnvelope(points:[.init(time:.zero,value:0),.init(time:.init(value:1,timescale:2),value:1),.init(time:.init(value:2,timescale:1),value:0)],evaluationOffset:.init(value:1,timescale:8))
    let clip=Clip(assetID:asset.id,duration:.init(value:2,timescale:1),sourceStart:.init(value:1,timescale:1),volume:volume,loopFade:fade)
    let source=EditorStore();source.replace(.init(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[clip])]),assets:[asset]));source.selection=clip.id
    let board=NSPasteboard(name:.init(UUID().uuidString));defer{board.releaseGlobally()}
    #expect(source.copySelection(to:board))
    let data=try #require(board.data(forType:EditorStore.clipClipboardType))
    var json=try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    #expect(json["projectVersion"] as? Int==ProjectDocument.currentVersion)
    let target=EditorStore(),baseline=target.document
    json["projectVersion"]=ProjectDocument.currentVersion+1
    board.setData(try JSONSerialization.data(withJSONObject:json),forType:EditorStore.clipClipboardType)
    target.pasteSelection(from:board);#expect(target.document==baseline)
    board.setData(data,forType:EditorStore.clipClipboardType)
    target.pasteSelection(from:board)
    let pasted=try #require(target.document.sequence.tracks.first?.clips.first)
    #expect(pasted.id != clip.id && pasted.volume==volume && pasted.loopFade==fade)
    #expect(pasted.sourceStart==clip.sourceStart)
    try target.document.validate()
    target.undo();#expect(target.document==baseline)
}
