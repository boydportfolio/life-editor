import Foundation
import LifeCore

struct PropertyGraphProposal {
    let baseline:ProjectDocument
    let document:ProjectDocument
    let clipID:UUID
    let identity:String
}

enum PropertyGraphError:Error,LocalizedError {
    case unavailable,selection,bounds,collision,stale
    var errorDescription:String? {
        switch self {
        case .unavailable:"This property cannot be edited here."
        case .selection:"Select visible keys to edit."
        case .bounds:"Keep keys inside the clip and property range."
        case .collision:"Keys cannot cross or share the same time."
        case .stale:"The project or selection changed. Start the edit again."
        }
    }
}

/// Graph gestures build isolated candidates. Authoritative state changes only
/// once, on release/Apply; Escape and stale gestures never need rollback.
enum PropertyGraphEditing {
    static func moving(target:PropertyAnimation,ids:Set<UUID>,timeDelta:RationalTime,valueDelta:Double,
                       clipID:UUID,in baseline:ProjectDocument)throws->PropertyGraphProposal {
        try baseline.validate()
        guard timeDelta.timescale<=1_000_000_000,abs(timeDelta.seconds)<=86400,valueDelta.isFinite,
              let t=baseline.sequence.tracks.firstIndex(where:{$0.clips.contains{$0.id==clipID}}),
              let c=baseline.sequence.tracks[t].clips.firstIndex(where:{$0.id==clipID}) else{throw PropertyGraphError.bounds}
        guard !baseline.sequence.tracks[t].isLocked else{throw DocumentError.lockedTrack}
        let clip=baseline.sequence.tracks[t].clips[c]
        guard let i=clip.propertyAnimations?.firstIndex(where:{$0.identity==target.identity}),
              let original=clip.propertyAnimations?[i],let range=original.range(in:clip),original.isValid(in:clip) else{throw PropertyGraphError.unavailable}
        let visible=Set(original.points.compactMap{point->UUID? in
            guard let local=try? original.localTime(for:point),local >= .zero,local<=clip.duration else{return nil}
            return point.id
        })
        guard !ids.isEmpty,ids.isSubset(of:visible) else{throw PropertyGraphError.selection}
        var result=original
        for index in result.points.indices where ids.contains(result.points[index].id) {
            let local=try original.localTime(for:original.points[index]).checkedAdding(timeDelta)
            let value=original.points[index].value+valueDelta
            guard local >= .zero,local<=clip.duration,value.isFinite,range.contains(value) else{throw PropertyGraphError.bounds}
            result.points[index].time=try original.elapsedTime(at:local)
            result.points[index].value=value
        }
        // A trim may leave negative original-clock headroom. Rebase the whole
        // curve and offset together; hidden knots retain exact local positions.
        if let minimum=result.points.map(\.time).min(),minimum < .zero {
            let shift=try RationalTime.zero.checkedSubtracting(minimum)
            for index in result.points.indices{result.points[index].time=try result.points[index].time.checkedAdding(shift)}
            result.evaluationOffset=try result.evaluationOffset.checkedAdding(shift)
        }
        guard zip(result.points,result.points.dropFirst()).allSatisfy({$0.time<$1.time}) else{throw PropertyGraphError.collision}
        guard result.isValid(in:clip) else{throw PropertyGraphError.bounds}
        var document=baseline
        document.sequence.tracks[t].clips[c].propertyAnimations?[i]=result
        try document.validate()
        return .init(baseline:baseline,document:document,clipID:clipID,identity:target.identity)
    }
}

extension EditorStore {
    @discardableResult func setPropertyGraphInterpolation(_ target:PropertyAnimation,ids:Set<UUID>,mode:Interpolation)->Bool {
        do {
            let validated=try proposePropertyGraphEdit(target,ids:ids,timeDelta:.zero,valueDelta:0)
            var next=validated.document
            guard let t=next.sequence.tracks.firstIndex(where:{$0.clips.contains{$0.id==validated.clipID}}),
                  let c=next.sequence.tracks[t].clips.firstIndex(where:{$0.id==validated.clipID}),
                  let a=next.sequence.tracks[t].clips[c].propertyAnimations?.firstIndex(where:{$0.identity==target.identity}) else{throw PropertyGraphError.unavailable}
            for p in next.sequence.tracks[t].clips[c].propertyAnimations![a].points.indices where ids.contains(next.sequence.tracks[t].clips[c].propertyAnimations![a].points[p].id) {
                next.sequence.tracks[t].clips[c].propertyAnimations![a].points[p].interpolation=mode
            }
            try next.validate()
            return commitPropertyGraphEdit(.init(baseline:validated.baseline,document:next,clipID:validated.clipID,identity:validated.identity))
        }catch{self.error=error.localizedDescription;return false}
    }
    func proposePropertyGraphEdit(_ target:PropertyAnimation,ids:Set<UUID>,timeDelta:RationalTime,valueDelta:Double,
                                  baseline:ProjectDocument? = nil)throws->PropertyGraphProposal {
        let original=baseline ?? document
        guard document==original,let clip=selectedClip,canEditPropertyKeys,supportsPropertyAnimation(target),
              !(playing && switchArmed) else{throw PropertyGraphError.stale}
        return try PropertyGraphEditing.moving(target:target,ids:ids,timeDelta:timeDelta,valueDelta:valueDelta,clipID:clip.id,in:original)
    }
    @discardableResult func commitPropertyGraphEdit(_ proposal:PropertyGraphProposal)->Bool {
        guard document==proposal.baseline,selection==proposal.clipID,canEditPropertyKeys,!(playing && switchArmed),
              let target=propertyAnimationChoices.first(where:{$0.identity==proposal.identity}),supportsPropertyAnimation(target) else{
            error=PropertyGraphError.stale.localizedDescription;return false
        }
        if proposal.document != document{replace(proposal.document)}
        return document==proposal.document
    }
}
