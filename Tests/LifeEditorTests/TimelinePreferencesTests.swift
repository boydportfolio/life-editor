import Foundation
import Testing
@testable import LifeEditor

@Test func timelinePreferencesValidateDisplayAndMonitorValues()throws {
    let name="life-timeline-preferences-"+UUID().uuidString,defaults=try #require(UserDefaults(suiteName:name))
    defer{defaults.removePersistentDomain(forName:name)}
    #expect(TimelinePreferences.waveforms(in:defaults));#expect(TimelinePreferences.thumbnails(in:defaults))
    #expect(TimelinePreferences.snapTolerance(in:defaults)==8);#expect(TimelinePreferences.monitorVolume(in:defaults)==1)
    defaults.set(false,forKey:"showTimelineWaveforms");defaults.set(false,forKey:"showTimelineThumbnails")
    defaults.set(18.0,forKey:"timelineSnapTolerance");defaults.set(0.25,forKey:"previewMonitorVolume")
    #expect(!TimelinePreferences.waveforms(in:defaults));#expect(!TimelinePreferences.thumbnails(in:defaults))
    #expect(TimelinePreferences.snapTolerance(in:defaults)==18);#expect(TimelinePreferences.monitorVolume(in:defaults)==0.25)
    defaults.set(Double.infinity,forKey:"timelineSnapTolerance");defaults.set(-2.0,forKey:"previewMonitorVolume")
    #expect(TimelinePreferences.snapTolerance(in:defaults)==8);#expect(TimelinePreferences.monitorVolume(in:defaults)==1)
}
