import Foundation
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func masterGainEditingAndLoudnessApplyRejectStaleOrPendingMixes()throws {
    let store=EditorStore(),original=store.document
    #expect(store.setMasterGain(-8));let changed=store.document
    #expect(store.masterGainDB == -8);store.undo();#expect(store.document==original);store.redo();#expect(store.document==changed)
    let measured=AudioMeasurement(peakDBFS:-3,rmsDBFS:-14,loudnessLUFS:-14,sampleCount:48000)
    let suggestion=try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:-8,targetLUFS:-18)
    #expect(store.applyMasterLoudness(suggestion,baseline:changed));#expect(store.masterGainDB == -12)
    let applied=store.document
    #expect(!store.applyMasterLoudness(suggestion,baseline:changed));#expect(store.document==applied)
    #expect(!store.setMasterGain(2));#expect(store.document==applied)
    store.undo();#expect(store.document==changed)
    store.playing=true;store.switchArmed=true
    #expect(!store.setMasterGain(-3));#expect(store.document==changed)
    store.playing=false;store.switchArmed=false
    store.beginGesture();store.setMasterGain(-2);store.setMasterGain(-4);store.setMasterGain(-6);store.endGesture()
    store.undo();#expect(store.document==changed)
}
