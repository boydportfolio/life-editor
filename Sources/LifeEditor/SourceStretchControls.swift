import SwiftUI
import LifeCore

extension EditorStore {
    func stretchSelected(to seconds: Double) {
        guard placementProposal == nil, !(playing && switchArmed) else {
            error = "Apply or cancel placement and stop camera recording before stretching."; return
        }
        guard let id = selection else { return }
        do {
            guard seconds.isFinite, seconds > 0, seconds <= 86400 else { throw SourceStretchError.invalidDuration }
            let duration = RationalTime(value: Int64((seconds * 48000).rounded()), timescale: 48000)
            let candidate = try SourceStretchEditing.proposal(clipID: id, duration: duration, in: document)
            replace(candidate.document)
        } catch { self.error = error.localizedDescription }
    }
}

struct SourceStretchControls: View {
    @ObservedObject var store: EditorStore
    @State private var expanded = false
    @State private var seconds = 1.0
    private var track: Track? { store.document.sequence.tracks.first { $0.clips.contains { $0.id == store.selection } } }
    private var proposal: Result<SourceStretchProposal, Error> {
        Result {
            guard let id = store.selection, seconds.isFinite, seconds > 0, seconds <= 86400 else { throw SourceStretchError.invalidDuration }
            return try SourceStretchEditing.proposal(clipID: id,
                duration: .init(value: Int64((seconds * 48000).rounded()), timescale: 48000), in: store.document)
        }
    }
    var body: some View {
        if let track, track.kind == .audio || track.kind == .video {
            DisclosureGroup("Stretch", isExpanded: $expanded) {
                VStack(spacing: 8) {
                    HStack {
                        TextField("Duration", value: $seconds, format: .number.precision(.fractionLength(5)))
                            .textFieldStyle(.roundedBorder).accessibilityLabel("Stretch duration seconds")
                        Text("s").foregroundStyle(.secondary)
                    }
                    if expanded { switch proposal {
                    case .success(let candidate):
                        Text(String(format: "%.6f s · %.6f×", candidate.duration.seconds, candidate.speed))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            .accessibilityLabel("Resulting duration and speed")
                        Button("Stretch") { store.stretchSelected(to: seconds) }
                            .disabled(store.placementProposal != nil || track.isLocked || store.terminating)
                            .help("Change speed to fit this duration, preserving the source window")
                    case .failure(let error):
                        Text(error.localizedDescription).font(.caption).foregroundStyle(.secondary)
                    } }
                }.padding(.top, 8)
            }
            .onAppear { seconds = store.selectedClip?.duration.seconds ?? 1 }
            .onChange(of: store.selection) { _, _ in seconds = store.selectedClip?.duration.seconds ?? 1 }
        }
    }
}
