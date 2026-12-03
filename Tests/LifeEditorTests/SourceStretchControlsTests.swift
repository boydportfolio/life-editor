import Foundation
import Testing
import LifeCore
@testable import LifeEditor

@Test @MainActor func stretchControlsCommitOnceRevalidateAndRespectQuitAndRecording() throws {
    let source = MediaAsset(url: URL(fileURLWithPath: "/tmp/stretch-controls.wav"), kind: .audio, duration: .init(value: 4, timescale: 1))
    let clip = Clip(assetID: source.id, duration: .init(value: 1, timescale: 1))
    let document = ProjectDocument(sequence: .init(tracks: [.init(name: "Audio", kind: .audio, clips: [clip])]), assets: [source])
    let store = EditorStore(); store.replace(document); store.selection = clip.id
    store.stretchSelected(to: 2)
    let changed = store.document
    #expect(changed.sequence.tracks[0].clips[0].speed == 0.5)
    store.undo(); #expect(store.document == document)
    store.redo(); #expect(store.document == changed)
    for invalid in [Double.nan, .infinity, -1, 0, 100000] {
        store.stretchSelected(to: invalid); #expect(store.document == changed)
    }
    store.terminating = true; store.stretchSelected(to: 1); #expect(store.document == changed)
    store.terminating = false; store.playing = true; store.switchArmed = true
    store.stretchSelected(to: 1); #expect(store.document == changed)
    store.playing = false; store.switchArmed = false
    var locked = changed; locked.sequence.tracks[0].isLocked = true; store.replace(locked)
    store.stretchSelected(to: 1); #expect(store.document == locked)
}
