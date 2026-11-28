import Foundation
import Testing
@testable import LifeEditor

@MainActor @Test func switchingProjectsClearsCancelledImportWithoutClearingNewImport() async throws {
    let store=EditorStore(),generation=store.projectGeneration
    store.busy=true;store.importProgress=0.6
    let old=Task{@MainActor in
        defer{if generation==store.projectGeneration{store.busy=false;store.importTask=nil}}
        try? await Task.sleep(for:.seconds(30))
    }
    store.importTask=old
    store.newProject()
    #expect(!store.busy);#expect(store.importProgress==0);#expect(store.importTask==nil)
    #expect(store.projectGeneration != generation)
    store.busy=true // A newer import must survive cancellation cleanup from the old one.
    await old.value
    #expect(store.busy)
    store.busy=false
}
