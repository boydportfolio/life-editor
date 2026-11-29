import Foundation
import LifeCore

extension EditorStore {
    func setTrackBlendMode(_ mode:TrackBlendMode,trackID:UUID) {
        guard !terminating,let index=document.sequence.tracks.firstIndex(where:{$0.id==trackID}) else{return}
        let track=document.sequence.tracks[index]
        guard !track.isLocked else{error="Unlock the track to edit.";return}
        guard track.kind != .audio,track.kind != .adjustment else{return}
        var next=document;next.sequence.tracks[index].blendMode=mode == .normal ? nil:mode
        if next != document{replace(next)}
    }
}
