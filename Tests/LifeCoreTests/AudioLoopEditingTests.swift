import Foundation
import Testing
import LifeCore

private func loopFixture(points: [AutomationPoint] = []) -> (ProjectDocument, Clip) {
    let asset = MediaAsset(url: URL(fileURLWithPath: "/tmp/loop.wav"), kind: .audio, duration: .init(value: 4, timescale: 1))
    let clip = Clip(assetID: asset.id, start: .init(value: 1, timescale: 1), duration: .init(value: 2, timescale: 1),
                    sourceStart: .init(value: 1, timescale: 1), volume: .init(baseValue: 0.5, points: points))
    return (ProjectDocument(sequence: .init(tracks: [.init(name: "Music", kind: .audio, clips: [clip])]), assets: [asset]), clip)
}

@MainActor @Test func audioLoopCrossfadesPersistAndUndoAsOneEdit() throws {
    let (original, clip) = loopFixture()
    let candidate = try AudioLoopEditing.repeating(clipID: clip.id, count: 4, crossfade: .init(value: 1, timescale: 2), curve: .linear, in: original)
    let passes = candidate.sequence.tracks.flatMap(\.clips).sorted { $0.start < $1.start }
    #expect(passes.count == 4); #expect(candidate.sequence.tracks.count == 2)
    #expect(passes.map(\.start) == [.init(value: 1, timescale: 1), .init(value: 5, timescale: 2), .init(value: 4, timescale: 1), .init(value: 11, timescale: 2)])
    #expect(candidate.sequence.duration == RationalTime(value: 15, timescale: 2))
    #expect(passes.allSatisfy { $0.sourceStart == clip.sourceStart && $0.duration == clip.duration })
    #expect(Set(passes.compactMap(\.groupID)).count == 1)
    for i in 0..<3 {
        let outgoing = passes[i].volume.value(at: .init(value: 7, timescale: 4))
        let incoming = passes[i + 1].volume.value(at: .init(value: 1, timescale: 4))
        #expect(abs(outgoing + incoming - 0.5) < 0.000001)
    }
    #expect(try ProjectDocument.decode(candidate.encoded()) == candidate)
    let editor = ProjectEditor(document: original); try editor.perform(.replace(candidate))
    editor.undo(); #expect(editor.document == original); editor.redo(); #expect(editor.document == candidate)
}

@Test func audioLoopEqualPowerAndZeroCrossfadePreserveClocks() throws {
    let (original, clip) = loopFixture()
    let candidate = try AudioLoopEditing.repeating(clipID: clip.id, count: 3, crossfade: .init(value: 1, timescale: 1), in: original)
    let passes = candidate.sequence.tracks.flatMap(\.clips).sorted { $0.start < $1.start }
    let a = passes[0].volume.value(at: .init(value: 3, timescale: 2)) / 0.5
    let b = passes[1].volume.value(at: .init(value: 1, timescale: 2)) / 0.5
    #expect(abs(a * a + b * b - 1) < 0.000001)
    let points = [AutomationPoint(time: .zero, value: 0), .init(time: .init(value: 1, timescale: 1), value: 1, interpolation: .eased)]
    let (automated, source) = loopFixture(points: points)
    let repeatWithoutFades = try AudioLoopEditing.repeating(clipID: source.id, count: 2, crossfade: .zero, in: automated)
    let copied = repeatWithoutFades.sequence.tracks[0].clips[1]
    for tick in 0...20 {
        let time = RationalTime(value: Int64(tick), timescale: 10)
        #expect(copied.volume.value(at: time) == source.volume.value(at: time))
    }
    #expect(Set(copied.volume.points.map(\.id)).isDisjoint(with: source.volume.points.map(\.id)))
    let crossfaded = try AudioLoopEditing.repeating(clipID: source.id, count: 2, crossfade: .init(value: 1, timescale: 1), in: automated)
    #expect(crossfaded.sequence.tracks.flatMap(\.clips).allSatisfy{$0.volume==source.volume && $0.loopFade != nil})
}

@Test func audioLoopRejectsDestructivePlacementsAndInvalidRequests() throws {
    let (original, clip) = loopFixture()
    var occupied = original
    occupied.sequence.tracks[0].clips.append(Clip(start: .init(value: 5, timescale: 1), duration: .init(value: 1, timescale: 1)))
    #expect(throws: DocumentError.overlap) { try AudioLoopEditing.repeating(clipID: clip.id, count: 4, crossfade: .zero, in: occupied) }
    var locked = original; locked.sequence.tracks[0].isLocked = true
    #expect(throws: DocumentError.lockedTrack) { try AudioLoopEditing.repeating(clipID: clip.id, count: 2, crossfade: .zero, in: locked) }
    var linked = original; linked.sequence.tracks[0].clips[0].linkID = UUID()
    #expect(throws: AudioLoopError.linked) { try AudioLoopEditing.repeating(clipID: clip.id, count: 2, crossfade: .zero, in: linked) }
    var camera = original; camera.sequence.multicamGroups = [.init(angleAssetIDs: [], masterAudioAssetID: clip.assetID)]
    #expect(throws: AudioLoopError.multicam) { try AudioLoopEditing.repeating(clipID: clip.id, count: 2, crossfade: .zero, in: camera) }
    #expect(throws: AudioLoopError.invalidCount) { try AudioLoopEditing.repeating(clipID: clip.id, count: 129, crossfade: .zero, in: original) }
    #expect(throws: AudioLoopError.invalidCrossfade) { try AudioLoopEditing.repeating(clipID: clip.id, count: 2, crossfade: .init(value: 3, timescale: 1), in: original) }
    #expect(original.sequence.tracks[0].clips == [clip])
}
