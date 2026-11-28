import Foundation
import LifeCore

extension EditorStore {
    /// Called at startup/new-project and when the corresponding preference changes.
    func applyEditingPreferences(in defaults:UserDefaults = .standard) {
        player.volume=Float(EditorPreferences.previewMonitorVolume(in:defaults))
        snapping=EditorPreferences.bool("defaultSnapping",default:true,in:defaults)
        gridVisible=EditorPreferences.bool("defaultGridVisible",default:true,in:defaults)
        gridMode=TimelineGridMode(rawValue:defaults.string(forKey:"defaultGridMode") ?? "time") ?? .time
        metronomeGain=EditorPreferences.number("metronomeDefaultGain",default:0.12,range:0...1,in:defaults)
        metronomeSubdivisions=EditorPreferences.bool("metronomeDefaultSubdivisions",default:false,in:defaults)
        transcriptionLocaleIdentifier=defaults.string(forKey:"transcriptionLocale") ?? Locale.current.identifier
    }
    @discardableResult func setProjectConfiguration(width:Int,height:Int,numerator:Int64,denominator:Int64)->Bool {
        guard !busy,placementProposal==nil,!(switchArmed && playing) else{error="Finish the current import or placement and stop camera recording before changing project settings.";return false}
        do {
            try VideoConfiguration.dimensions(width:width,height:height)
            let rate=try VideoConfiguration.rate(numerator:numerator,denominator:denominator)
            var next=document
            next.sequence.settings.width=width;next.sequence.settings.height=height
            next.sequence.settings.frameRate=rate
            next.sequence.settings.canvasIsExplicit=true;next.sequence.settings.frameRateIsExplicit=true
            try next.validate()
            replace(next)
            return document==next
        }catch{self.error=error.localizedDescription;return false}
    }
}
