import Foundation

enum TimelinePreferences {
    static func waveforms(in defaults:UserDefaults = .standard)->Bool {
        EditorPreferences.bool("showTimelineWaveforms",default:true,in:defaults)
    }
    static func thumbnails(in defaults:UserDefaults = .standard)->Bool {
        EditorPreferences.bool("showTimelineThumbnails",default:true,in:defaults)
    }
    static func snapTolerance(in defaults:UserDefaults = .standard)->Double {
        EditorPreferences.number("timelineSnapTolerance",default:8,range:2...24,in:defaults)
    }
    static func monitorVolume(in defaults:UserDefaults = .standard)->Float {
        Float(EditorPreferences.number("previewMonitorVolume",default:1,range:0...1,in:defaults))
    }
}
