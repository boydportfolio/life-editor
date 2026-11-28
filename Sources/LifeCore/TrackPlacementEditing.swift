import Foundation

public enum TrackPlacementError:Error,LocalizedError,Equatable {
    case incompatible,relationships,multicam,transition
    public var errorDescription:String? {
        switch self {
        case .incompatible:return "Move the clip to a matching track."
        case .relationships:return "Move linked or grouped clips together on their existing tracks, or unlink/ungroup before changing tracks."
        case .multicam:return "Use camera controls for tracks belonging to a multicam group."
        case .transition:return "Remove this clip’s boundary transition before changing tracks."
        }
    }
}

/// Cross-track placement never changes source content, track state or other clips.
/// Ambiguous relationships require an explicit separate edit rather than unlinking.
public enum TrackPlacementEditing {
    public static func moving(clipID:UUID,to trackID:UUID,at time:RationalTime,in document:ProjectDocument)throws->ProjectDocument {
        try document.validate()
        guard let sourceIndex=document.sequence.tracks.firstIndex(where:{$0.clips.contains{$0.id==clipID}}),
              let destinationIndex=document.sequence.tracks.firstIndex(where:{$0.id==trackID}),
              let original=document.sequence.tracks[sourceIndex].clips.first(where:{$0.id==clipID}) else{throw DocumentError.clipNotFound}
        let source=document.sequence.tracks[sourceIndex],destination=document.sequence.tracks[destinationIndex]
        guard !source.isLocked,!destination.isLocked else{throw DocumentError.lockedTrack}
        guard source.kind==destination.kind else{throw TrackPlacementError.incompatible}
        guard original.linkID==nil,original.groupID==nil else{throw TrackPlacementError.relationships}
        guard !TrackDuplication.isMulticamMember(source,in:document),!TrackDuplication.isMulticamMember(destination,in:document) else{throw TrackPlacementError.multicam}
        guard !(document.sequence.transitions ?? []).contains(where:{$0.leftClipID==clipID || $0.rightClipID==clipID}) else{throw TrackPlacementError.transition}
        var result=document,clip=original
        clip.start=try source.kind == .audio ? FrameRate(numerator:48000).checkedQuantized(time):document.sequence.settings.frameRate.checkedQuantized(time)
        result.sequence.tracks[sourceIndex].clips.removeAll{$0.id==clipID}
        result.sequence.tracks[destinationIndex].clips.append(clip)
        result.sequence.tracks[destinationIndex].clips.sort{$0.start<$1.start}
        try result.validate()
        return result
    }
}
