import Foundation
import AppKit
import SwiftUI
import Testing
import LifeCore
@testable import LifeEditor

@MainActor @Test func preferencesRejectCorruptDefaultsAndPreserveExactNewProjectClock()throws {
    let suite="life-preferences-\(UUID())"
    let defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    #expect(EditorPreferences.autosaveEnabled(in:defaults))
    #expect(EditorPreferences.autosaveDelay(in:defaults)==2)
    #expect(EditorPreferences.useProxies(in:defaults))
    defaults.set(Double.nan,forKey:"autosaveDelay")
    defaults.set(-10.0,forKey:"defaultStillDuration")
    #expect(EditorPreferences.autosaveDelay(in:defaults)==2)
    #expect(EditorPreferences.stillDuration(in:defaults)==5)
    defaults.set(false,forKey:"newProjectMatchSource")
    defaults.set(4096.0,forKey:"newProjectWidth");defaults.set(2160.0,forKey:"newProjectHeight")
    defaults.set(24000.0,forKey:"newProjectRateNumerator");defaults.set(1001.0,forKey:"newProjectRateDenominator")
    let settings=EditorPreferences.initialProjectSettings(in:defaults)
    #expect(settings.width==4096 && settings.height==2160)
    #expect(settings.frameRate==FrameRate(numerator:24000,denominator:1001))
    #expect(settings.canvasIsExplicit==true && settings.frameRateIsExplicit==true)
    #expect(EditorStore.firstVideoSettings(width:1280,height:720,rate:60,current:settings)==settings)
    defaults.set(1.0,forKey:"newProjectRateDenominator")
    #expect(EditorPreferences.initialProjectSettings(in:defaults).frameRate==FrameRate())
}

@MainActor @Test func projectConfigurationPersistsWithoutChangingClipTimesAndUndoes()throws {
    let store=EditorStore();store.addManualCaption()
    let original=store.document
    #expect(store.setProjectConfiguration(width:2048,height:1080,numerator:24000,denominator:1001))
    let result=store.document
    #expect(result.sequence.tracks==original.sequence.tracks)
    #expect(result.sequence.settings.frameRate==FrameRate(numerator:24000,denominator:1001))
    #expect(result.sequence.settings.frameRateIsExplicit==true)
    #expect(try ProjectDocument.decode(result.encoded())==result)
    store.undo();#expect(store.document==original)
    store.redo();#expect(store.document==result)
    for invalid in [(0,1080,Int64(30),Int64(1)),(20000,1080,30,1),(16384,16384,30,1),(1920,1080,0,1),(1920,1080,30,0),(1920,1080,241,1)] {
        #expect(!store.setProjectConfiguration(width:invalid.0,height:invalid.1,numerator:invalid.2,denominator:invalid.3))
        #expect(store.document==result)
    }
    store.busy=true
    #expect(!store.setProjectConfiguration(width:1280,height:720,numerator:25,denominator:1))
    #expect(store.document==result)
}

@Test func videoPresetCatalogHasValidEvenDimensionsAndExactFractionalRates()throws {
    #expect(VideoResolutionPreset.all.count>=20)
    #expect(Set(VideoResolutionPreset.all.map(\.id)).count==VideoResolutionPreset.all.count)
    for preset in VideoResolutionPreset.all{try VideoConfiguration.dimensions(width:preset.width,height:preset.height,forExport:true)}
    for preset in VideoRatePreset.all{#expect(try VideoConfiguration.rate(numerator:preset.numerator,denominator:preset.denominator)==preset.rate)}
    #expect(throws:VideoConfigurationError.self){try VideoConfiguration.dimensions(width:1921,height:1080,forExport:true)}
    #expect(throws:VideoConfigurationError.self){try VideoConfiguration.rate(numerator:240000,denominator:1)}
}

@MainActor @Test func editingPreferencesUpdateRuntimeWithoutEditingTheProject()throws {
    let suite="life-editing-preferences-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    defaults.set(false,forKey:"defaultSnapping");defaults.set(false,forKey:"defaultGridVisible");defaults.set("frames",forKey:"defaultGridMode")
    defaults.set(0.4,forKey:"metronomeDefaultGain");defaults.set(true,forKey:"metronomeDefaultSubdivisions")
    let store=EditorStore(),original=store.document
    store.applyEditingPreferences(in:defaults)
    #expect(!store.snapping && !store.gridVisible && store.gridMode == .frames)
    #expect(store.metronomeGain==0.4 && store.metronomeSubdivisions)
    #expect(store.document==original && !store.dirty)
}

@MainActor @Test func projectSettingsAndPreferencesFitWithoutChangingProject()throws {
    _ = NSApplication.shared
    let store=EditorStore(),original=store.document
    let preferences=NSHostingView(rootView:PreferencesView().environmentObject(store))
    preferences.frame=NSRect(x:0,y:0,width:720,height:570);preferences.layoutSubtreeIfNeeded()
    #expect(preferences.fittingSize.width<=720 && preferences.fittingSize.height<=570)
    let project=NSHostingView(rootView:ProjectSettingsControls(store:store))
    project.frame=NSRect(x:0,y:0,width:480,height:400);project.layoutSubtreeIfNeeded()
    #expect(project.fittingSize.width<=480)
    #expect(store.document==original && !store.dirty)
}
