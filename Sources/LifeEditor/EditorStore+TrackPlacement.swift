import Foundation
import LifeCore

extension EditorStore {
    var compatibleClipDestinationTracks:[Track] {
        guard let source=document.sequence.tracks.first(where:{$0.clips.contains{$0.id==selection}}) else{return []}
        return document.sequence.tracks.filter{$0.id != source.id && $0.kind==source.kind && !$0.isLocked && !TrackDuplication.isMulticamMember($0,in:document)}
    }
    func moveSelectedClip(to trackID:UUID){
        guard selectedIDs.count<=1,let clip=selectedClip else{error="Select one clip to change its track.";return}
        do{replace(try TrackPlacementEditing.moving(clipID:clip.id,to:trackID,at:clip.start,in:document))}
        catch{self.error=Self.message(error)}
    }
    func nudgeSelectedClips(_ direction:Int,sample:Bool=false){
        guard !selectedIDs.isEmpty else{return}
        if sample {
            let clips=document.sequence.tracks.flatMap(\.clips)
            var related=selectedIDs
            while true {
                let selected=clips.filter{related.contains($0.id)},links=Set(selected.compactMap(\.linkID)),groups=Set(selected.compactMap(\.groupID))
                let expanded=Set(clips.filter{related.contains($0.id) || $0.linkID.map(links.contains)==true || $0.groupID.map(groups.contains)==true}.map(\.id))
                if expanded==related{break};related=expanded
            }
            if document.sequence.tracks.contains(where:{$0.kind != .audio && $0.clips.contains{related.contains($0.id)}}){error="Sample nudging is available for audio-only selections and relationships. Use frame nudging for visual clips.";return}
        }
        let interval=sample ? RationalTime(value:1,timescale:48000):document.sequence.settings.frameRate.frameDuration
        do{apply(.moveMany(clipIDs:selectedIDs,delta:try interval.checkedScaled(by:direction<0 ? -1:1)))}
        catch{self.error=Self.message(error)}
    }
}
