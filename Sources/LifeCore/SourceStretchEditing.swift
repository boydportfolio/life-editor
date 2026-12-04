import Foundation

public enum SourceStretchError: Error, LocalizedError {
    case unsupported, relationships, invalidDuration
    public var errorDescription: String? {
        switch self {
        case .unsupported: return "Select an ordinary audio or video clip to stretch."
        case .relationships: return "Unlink and ungroup this clip before stretching; use multicam timing controls for camera groups."
        case .invalidDuration: return "Choose a positive duration requiring a speed from 0.1× to 16×."
        }
    }
}

public struct SourceStretchProposal: Sendable {
    public let document: ProjectDocument
    public let duration: RationalTime
    public let speed: Double
}

/// Uses the existing constant-rate source clock and automation remapping. The
/// result reports the exact duration represented by the micro-rational speed,
/// so the interface can review it before committing. No source is rewritten.
@MainActor public enum SourceStretchEditing {
    public static func proposal(clipID: UUID, duration: RationalTime,
                                in document: ProjectDocument) throws -> SourceStretchProposal {
        try document.validate()
        guard duration > .zero, duration.seconds.isFinite, duration.seconds <= 86400,
              duration.timescale <= 1_000_000_000 else { throw SourceStretchError.invalidDuration }
        guard let track = document.sequence.tracks.first(where: { $0.clips.contains { $0.id == clipID } }),
              let clip = track.clips.first(where: { $0.id == clipID }) else { throw DocumentError.clipNotFound }
        guard !track.isLocked else { throw DocumentError.lockedTrack }
        guard (track.kind == .audio || track.kind == .video), clip.freezeFrame == nil,
              clip.title == nil, clip.graphic == nil,
              let asset = document.assets.first(where: { $0.id == clip.assetID }),
              asset.kind == .audio || asset.kind == .video else { throw SourceStretchError.unsupported }
        guard clip.linkID == nil, clip.groupID == nil,
              !TrackDuplication.isMulticamMember(track, in: document) else { throw SourceStretchError.relationships }
        let speed = clip.speed * clip.duration.seconds / duration.seconds
        guard speed.isFinite, ClipSpeedLimits.range.contains(speed) else { throw SourceStretchError.invalidDuration }
        let editor = ProjectEditor(document: document)
        try editor.perform(.retime(clipID: clipID, speed: speed, preservesPitch: clip.preservesPitch))
        let changed = editor.document.sequence.tracks.flatMap(\.clips).first { $0.id == clipID }!
        return .init(document: editor.document, duration: changed.duration, speed: changed.speed)
    }
}
