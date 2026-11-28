import AppKit
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func exportQuitCanBeDeclinedAndDeferredUntilNativeCleanupCompletes()async throws {
    _ = NSApplication.shared
    let store=EditorStore(),delegate=EditorAppDelegate()
    delegate.store=store;delegate.queue=BatchExportQueue()
    store.exportingFrame=true
    var cleanup:CheckedContinuation<Void,Never>?,replied=false
    store.frameExportTask=Task{@MainActor in
        try? await Task.sleep(for:.seconds(30))
        await withCheckedContinuation{cleanup=$0}
        store.exportingFrame=false
    }
    delegate.confirmExportQuit={false};delegate.terminationReply={replied=$0}
    #expect(delegate.applicationShouldTerminate(NSApp) == .terminateCancel)
    #expect(!store.terminating && !replied)
    delegate.confirmExportQuit={true}
    #expect(delegate.applicationShouldTerminate(NSApp) == .terminateLater)
    #expect(store.terminating && !replied)
    for _ in 0..<1000{if cleanup != nil{break};await Task.yield()}
    let continuation=try #require(cleanup)
    #expect(!replied)
    #expect(delegate.applicationShouldTerminate(NSApp) == .terminateLater)
    continuation.resume()
    for _ in 0..<1000{if replied{break};await Task.yield()}
    #expect(replied && !store.exportingFrame)
}

@MainActor @Test func approvedQuitRejectsNewEditsDuringExportDrain()throws {
    let store=EditorStore()
    var baseline=store.document;baseline.name="Saved history";store.replace(baseline)
    #expect(store.canUndo)
    store.terminating=true
    #expect(!store.canUndo && !store.canRedo && !store.canRevert)
    var changed=baseline;changed.name="Should not apply"
    store.replace(changed)
    #expect(store.document==baseline)
    #expect(store.error != nil)
    store.undo();store.redo();store.newProject();store.duplicateProject();store.revertProject();store.restoreRecovery(ProjectDocument(name:"Recovery"));store.togglePlayback()
    #expect(store.document==baseline && !store.playing)
}
