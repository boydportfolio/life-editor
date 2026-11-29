import Foundation
import LifeCore

extension EditorStore {
    var selectedAcceptsMask:Bool {
        guard !selectedIsAdjustment,let clip=selectedClip,
              let track=document.sequence.tracks.first(where:{$0.clips.contains{$0.id==clip.id}}),track.kind != .audio else{return false}
        return clip.title != nil || clip.graphic != nil || document.assets.contains{$0.id==clip.assetID && $0.kind != .audio}
    }
    func setSelectedMask(_ mask:ClipMask?) {
        guard !terminating,selectedAcceptsMask else{return}
        guard mask?.isValid ?? true else{error="Keep the mask inside the canvas and use a feather between 0% and 50%.";return}
        editSelected{$0.mask=mask}
        if mask==nil{editingMask=false}
    }
    func commitMask(_ mask:ClipMask,clipID:UUID,baseline:ProjectDocument,time:RationalTime) {
        guard !terminating,selection==clipID,document==baseline,playheadTime==time,editingMask else{return}
        setSelectedMask(mask)
    }
    func toggleMaskEditing(){
        guard !terminating,selectedAcceptsMask,let clip=selectedClip,clip.mask != nil else{return}
        guard !document.sequence.tracks.contains(where:{$0.isLocked && $0.clips.contains{$0.id==clip.id}}) else{error="Unlock the track to edit.";return}
        stopPlayback();drawingMode=0;cancelColorSampling();editingMask.toggle()
    }
}
