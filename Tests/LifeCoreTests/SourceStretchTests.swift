import Foundation
import Testing
@testable import LifeCore

@MainActor private func stretchFixture() -> (ProjectDocument, Clip) {
    let asset = MediaAsset(url: URL(fileURLWithPath: "/tmp/stretch.wav"), kind: .audio, duration: .init(value: 12, timescale: 1))
    let clip = Clip(assetID: asset.id, start: .init(value: 1, timescale: 1), duration: .init(value: 2, timescale: 1),
                    sourceStart: .init(value: 3, timescale: 1), volume: .init(points: [.init(time: .init(value: 1, timescale: 1), value: 0.5)]))
    return (.init(sequence: .init(tracks: [.init(name: "Audio", kind: .audio, clips: [clip])]), assets: [asset]), clip)
}

@Test @MainActor func stretchPreservesSourceWindowRemapsAutomationAndUndoes() throws {
    var (document, clip) = stretchFixture()
    document.sequence.markers = [.init(time: .init(value: 4, timescale: 1), name: "Beat", clipID: clip.id)]
    let proposal = try SourceStretchEditing.proposal(clipID: clip.id, duration: .init(value: 4, timescale: 1), in: document)
    let changed = proposal.document.sequence.tracks[0].clips[0]
    #expect(proposal.duration == .init(value: 4, timescale: 1) && proposal.speed == 0.5)
    #expect(changed.start == clip.start && changed.sourceStart == clip.sourceStart)
    #expect(try changed.checkedSourceTime(at: changed.end) == clip.checkedSourceTime(at: clip.end))
    #expect(changed.volume.points[0].time == .init(value: 2, timescale: 1))
    #expect(proposal.document.sequence.markers == document.sequence.markers)
    #expect(proposal.document.assets == document.assets)
    #expect(try ProjectDocument.decode(proposal.document.encoded()) == proposal.document)
    let editor = ProjectEditor(document: document)
    try editor.perform(.replace(proposal.document)); editor.undo()
    #expect(editor.document == document)
    editor.redo(); #expect(editor.document == proposal.document)
}

@Test @MainActor func stretchRejectsCollisionLocksRelationshipsAndInvalidDurations() throws {
    let (original, clip) = stretchFixture()
    for duration in [RationalTime.zero, .init(value: -1, timescale: 1), .init(value: 21, timescale: 1), .init(value: 1, timescale: 10)] {
        #expect(throws: SourceStretchError.self) { try SourceStretchEditing.proposal(clipID: clip.id, duration: duration, in: original) }
    }
    var collision = original
    collision.sequence.tracks[0].clips.append(.init(assetID: clip.assetID, start: clip.end, duration: .init(value: 1, timescale: 1)))
    #expect(throws: DocumentError.overlap) { try SourceStretchEditing.proposal(clipID: clip.id, duration: .init(value: 4, timescale: 1), in: collision) }
    var locked = original; locked.sequence.tracks[0].isLocked = true
    #expect(throws: DocumentError.lockedTrack) { try SourceStretchEditing.proposal(clipID: clip.id, duration: clip.duration, in: locked) }
    for grouped in [false, true] {
        var linked = original
        if grouped { linked.sequence.tracks[0].clips[0].groupID = UUID() }
        else { linked.sequence.tracks[0].clips[0].linkID = UUID() }
        #expect(throws: SourceStretchError.self) { try SourceStretchEditing.proposal(clipID: clip.id, duration: clip.duration, in: linked) }
    }
}

@Test @MainActor func stretchReportsRepresentedRateAndPreservesOtherTracks() throws {
    var (document, clip) = stretchFixture()
    document.assets[0].kind = .video; document.sequence.tracks[0].kind = .video
    let other = Track(name: "Overlay", kind: .title, clips: [.init(duration: .init(value: 8, timescale: 1), title: .init(text: "Overlay"))])
    document.sequence.tracks.append(other)
    let result = try SourceStretchEditing.proposal(clipID: clip.id, duration: .init(value: 3, timescale: 1), in: document)
    #expect(result.speed == 0.666667)
    #expect(result.duration == result.document.sequence.tracks[0].clips[0].duration)
    #expect(abs(result.duration.seconds - 3) < 0.00001)
    #expect(result.document.sequence.tracks[1] == other)
    let again = try SourceStretchEditing.proposal(clipID: clip.id, duration: .init(value: 2, timescale: 1), in: result.document)
    #expect(again.speed == 1 && again.duration == clip.duration)
}
