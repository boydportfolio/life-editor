import Foundation

public enum LoopCrossfade: String, CaseIterable, Codable, Sendable {
    case linear = "Linear", equalPower = "Equal power"
}

public enum AudioLoopError: Error, LocalizedError, Equatable {
    case audioOnly, linked, multicam, automatedCrossfade, invalidCount, invalidCrossfade, existingLoopFade
    public var errorDescription: String? {
        switch self {
        case .audioOnly: return "Select an audio clip. Detach video audio before looping."
        case .linked: return "Ungroup and unlink this clip before creating a loop."
        case .multicam: return "Loop audio outside the multicam group."
        case .automatedCrossfade: return "Choose zero crossfade to preserve existing volume points, or remove those points first."
        case .existingLoopFade: return "Remove this clip's loop fade before creating another loop. Volume points will be kept."
        case .invalidCount: return "Choose between 2 and 128 total passes."
        case .invalidCrossfade: return "Keep the crossfade between zero and half the clip duration."
        }
    }
}

/// Loops remain ordinary editable clips. Two alternating audio lanes provide
/// explicit overlaps; source media is never rewritten or silently overwritten.
public enum AudioLoopEditing {
    public static func repeating(clipID: UUID, count: Int, crossfade: RationalTime,
                                 curve: LoopCrossfade = .equalPower,
                                 in document: ProjectDocument) throws -> ProjectDocument {
        try document.validate()
        guard (2...128).contains(count) else { throw AudioLoopError.invalidCount }
        guard let t = document.sequence.tracks.firstIndex(where: { $0.clips.contains { $0.id == clipID } }),
              let c = document.sequence.tracks[t].clips.firstIndex(where: { $0.id == clipID }) else { throw DocumentError.clipNotFound }
        let track = document.sequence.tracks[t], original = track.clips[c]
        guard !track.isLocked else { throw DocumentError.lockedTrack }
        guard track.kind == .audio, original.assetID != nil, original.freezeFrame == nil,
              original.title == nil, original.graphic == nil else { throw AudioLoopError.audioOnly }
        guard original.linkID == nil, original.groupID == nil else { throw AudioLoopError.linked }
        guard !TrackDuplication.isMulticamMember(track, in: document) else { throw AudioLoopError.multicam }
        guard original.loopFade == nil else { throw AudioLoopError.existingLoopFade }
        guard crossfade >= .zero, crossfade <= (try original.duration.checkedScaled(by: 1, over: 2)) else { throw AudioLoopError.invalidCrossfade }
        let separateFade = !original.volume.points.isEmpty
        let stride = try original.duration.checkedSubtracting(crossfade)
        let end = try original.end.checkedAdding(stride.checkedScaled(by: Int64(count - 1)))
        guard end.seconds <= 86400 else { throw DocumentError.invalidTiming }
        // Reserve the entire extended interval, including space between the
        // alternating clips, rather than allowing other material inside a loop.
        guard !track.clips.contains(where: { $0.id != clipID && $0.start < end && $0.end > original.start }) else { throw DocumentError.overlap }
        var result = document
        var alternate = Track(name: track.name + " · Loop", kind: .audio,
                              isMuted: track.isMuted, isHidden: track.isHidden, isSoloed: track.isSoloed)
        let group = UUID()
        for pass in 0..<count {
            var clip = pass == 0 ? original : freshCopy(original)
            clip.start = try original.start.checkedAdding(stride.checkedScaled(by: Int64(pass)))
            clip.groupID = group
            if pass > 0 { clip.name = original.name + " · " + String(pass + 1) }
            if crossfade > .zero {
                let fade = try envelope(base: separateFade ? 1:original.volume.baseValue, duration: original.duration,
                                        fade: crossfade, fadeIn: pass > 0, fadeOut: pass < count - 1, curve: curve)
                if separateFade {clip.volume=original.volume;clip.loopFade=fade}
                else {clip.volume=fade}
            }
            if pass == 0 { result.sequence.tracks[t].clips[c] = clip }
            else if pass % 2 == 0 || crossfade == .zero { result.sequence.tracks[t].clips.append(clip) }
            else { alternate.clips.append(clip) }
            if pass > 0 {
                result.sequence.markers += document.sequence.markers.filter { $0.clipID == original.id }.map { marker in
                    var copy = marker; copy.id = UUID(); copy.clipID = clip.id; return copy
                }
            }
        }
        if !alternate.clips.isEmpty { result.sequence.tracks.insert(alternate, at: t + 1) }
        try result.validate()
        return result
    }

    private static func envelope(base: Double, duration: RationalTime, fade: RationalTime,
                                 fadeIn: Bool, fadeOut: Bool, curve: LoopCrossfade) throws -> AutomationEnvelope {
        var points: [AutomationPoint] = []
        // Equal-power fades use 32 explicit linear segments. Their stored points
        // are the definition of the curve, shared by preview, export and editing.
        let steps = curve == .linear ? 1 : 32
        if fadeIn {
            for i in 0...steps {
                let fraction = Double(i) / Double(steps)
                points.append(.init(time: try fade.checkedScaled(by: Int64(i), over: Int64(steps)),
                                    value: curve == .linear ? fraction : sin(fraction * .pi / 2)))
            }
        } else { points.append(.init(time: .zero, value: 1)) }
        if fadeOut {
            let start = try duration.checkedSubtracting(fade)
            for i in 0...steps {
                let fraction = Double(i) / Double(steps)
                let time = try start.checkedAdding(fade.checkedScaled(by: Int64(i), over: Int64(steps)))
                let value = curve == .linear ? 1 - fraction : cos(fraction * .pi / 2)
                if points.last?.time == time { points.removeLast() }
                points.append(.init(time: time, value: max(0, value)))
            }
        } else if points.last?.time != duration { points.append(.init(time: duration, value: 1)) }
        return .init(baseValue: base, points: points)
    }

    private static func freshCopy(_ original: Clip) -> Clip {
        var clip = original; clip.id = UUID(); clip.linkID = nil; clip.groupID = nil
        clip.volume.points = original.volume.points.map { var p = $0; p.id = UUID(); return p }
        clip.opacity.points = original.opacity.points.map { var p = $0; p.id = UUID(); return p }
        var ids: [UUID: UUID] = [:]
        clip.effects = original.effects?.map { var e = $0; e.id = UUID(); if ids[$0.id] == nil { ids[$0.id] = e.id }; return e }
        clip.propertyAnimations = original.propertyAnimations?.map {
            var a = $0; a.id = UUID(); a.effectID = $0.effectID.map { ids[$0] ?? $0 }
            a.points = a.points.map { var p = $0; p.id = UUID(); return p }; return a
        }
        if var animation = clip.visualAnimation {
            for i in animation.keyframes.indices { animation.keyframes[i].id = UUID() }; clip.visualAnimation = animation
        }
        return clip
    }
}
