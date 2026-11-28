import Foundation
import AppKit
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func derivedClipClipboardCarriesOriginalAndRemapsConflictingAssetIdentities()throws {
    _ = NSApplication.shared
    let original=MediaAsset(url:URL(fileURLWithPath:"/tmp/original-clip.wav"),kind:.audio,duration:.init(value:2,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:original.id,sourceStart:.zero,sourceDuration:original.duration,operation:.reverse)
    let prepared=MediaAsset(url:original.url,kind:.audio,duration:original.duration,preparedURL:URL(fileURLWithPath:"/tmp/prepared-reverse.wav"),derivation:recipe)
    let clip=Clip(assetID:prepared.id,duration:prepared.duration),store=EditorStore()
    let source=ProjectDocument(sequence:.init(tracks:[.init(name:"Prepared",kind:.audio,clips:[clip])]),assets:[original,prepared])
    store.replace(source);store.selection=clip.id
    let board=NSPasteboard(name:.init(UUID().uuidString));defer{board.releaseGlobally()}
    #expect(store.copySelection(to:board))
    store.playhead=3;store.pasteSelection(from:board)
    #expect(store.document.sequence.tracks.count==2);try store.document.validate()
    store.undo();#expect(store.document==source)
    let target=EditorStore()
    var conflict=original;conflict.url=URL(fileURLWithPath:"/tmp/different-recording.wav")
    let baseline=ProjectDocument(assets:[conflict]);target.replace(baseline)
    target.pasteSelection(from:board)
    let pasted=try #require(target.document.sequence.tracks.first?.clips.first)
    let derivative=try #require(target.document.assets.first{$0.id==pasted.assetID})
    let parent=try #require(target.document.assets.first{$0.id==derivative.derivation?.sourceAssetID})
    #expect(parent.id != conflict.id);#expect(parent.url==original.url)
    #expect(derivative.url==parent.url);#expect(derivative.preparedURL==prepared.preparedURL)
    #expect(!target.canRemoveLibraryAsset(parent.id))
    try target.document.validate();target.undo();#expect(target.document==baseline)
}
