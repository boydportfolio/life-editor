import Foundation
import LifeCore

extension EditorStore {
    var canEditSelectedLUT:Bool {
        selectedAcceptsVisualEffects && !busy && !terminating && placementProposal==nil && !(playing && switchArmed) &&
        !document.sequence.tracks.contains{$0.isLocked && $0.clips.contains{$0.id==selection}}
    }
    /// Import finishes only against the selection/document the user chose.
    @discardableResult func applyLUT(_ lut:CubeLUT,to clipID:UUID,replacing effectID:UUID?=nil,baseline:ProjectDocument)->Bool {
        guard selection==clipID,document==baseline,canEditSelectedLUT else{error="The selection or project changed. Import the look again.";return false}
        var appliedID:UUID?
        editSelected{clip in
            var effects=clip.effects ?? []
            if let effectID,let index=effects.firstIndex(where:{$0.id==effectID && $0.stableID==CubeLUT.stableID}) {
                effects[index].cubeLUT=lut;appliedID=effectID
            }else if effectID==nil {
                let effect=EffectInstance(stableID:CubeLUT.stableID,cubeLUT:lut)
                effects.append(effect);appliedID=effect.id
            }
            clip.effects=effects
        }
        return appliedID.map{id in selectedClip?.effects?.contains{$0.id==id && $0.cubeLUT==lut} == true} ?? false
    }
    func setLUTStrength(_ value:Double,effectID:UUID) {
        guard canEditSelectedLUT,value.isFinite,(0...1).contains(value) else{return}
        editSelected{clip in if let index=clip.effects?.firstIndex(where:{$0.id==effectID && $0.stableID==CubeLUT.stableID}){clip.effects?[index].strength=value}}
    }
    func toggleLUT(_ effectID:UUID) {
        guard canEditSelectedLUT else{return}
        editSelected{clip in if let index=clip.effects?.firstIndex(where:{$0.id==effectID && $0.stableID==CubeLUT.stableID}){clip.effects?[index].isEnabled.toggle()}}
    }
    func removeLUT(_ effectID:UUID) {
        guard canEditSelectedLUT else{return}
        editSelected{$0.effects?.removeAll{$0.id==effectID && $0.stableID==CubeLUT.stableID}}
    }
}
