import Foundation
import LifeCore

extension EditorStore {
    var masterGainDB:Double {MasterAudio.gainDB(in:document.sequence.settings)}
    @discardableResult func setMasterGain(_ value:Double)->Bool {
        guard placementProposal==nil,!(playing && switchArmed) else{error="Apply or cancel placement and stop camera recording before changing the master output.";return false}
        do {
            let next=try MasterAudio.settingGain(value,in:document)
            if next != document {replace(next)}
            return document==next
        }catch{self.error=error.localizedDescription;return false}
    }
    @discardableResult func applyMasterLoudness(_ suggestion:MasterLoudnessSuggestion,baseline:ProjectDocument)->Bool {
        guard document==baseline else{error=MasterAudioError.stale.localizedDescription;return false}
        return setMasterGain(suggestion.resultingGainDB)
    }
}
