import Foundation
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func masterLimiterControlsUndoAndRejectPendingQuitRecordingAndInvalidSettings()throws {
    let store=EditorStore(),original=store.document
    let limiter=MasterLimiterSettings(isEnabled:true,ceilingDBTP:-3,releaseMS:150)
    #expect(store.setMasterLimiter(limiter));let changed=store.document
    #expect(changed.sequence.settings.masterLimiter==limiter)
    store.undo();#expect(store.document==original);store.redo();#expect(store.document==changed)
    let rejectedInvalid = store.setMasterLimiter(.init(isEnabled:true,ceilingDBTP:.nan))
    #expect(!rejectedInvalid);#expect(store.document==changed)
    store.terminating=true;#expect(!store.setMasterLimiter(nil));#expect(store.document==changed);store.terminating=false
    store.playing=true;store.switchArmed=true
    #expect(!store.setMasterLimiter(nil));#expect(store.document==changed)
    store.playing=false;store.switchArmed=false
    store.beginGesture()
    store.setMasterLimiter(.init(isEnabled:true,ceilingDBTP:-4));store.setMasterLimiter(.init(isEnabled:true,ceilingDBTP:-5));store.endGesture()
    store.undo();#expect(store.document==changed)
    #expect(store.setMasterLimiter(nil));#expect(store.document==original)
}
