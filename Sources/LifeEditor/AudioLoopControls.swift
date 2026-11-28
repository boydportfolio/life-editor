import SwiftUI
import LifeCore

struct AudioLoopControls: View {
    @ObservedObject var store: EditorStore
    @State private var expanded = false
    @State private var passes = 4
    @State private var fade = 0.05
    @State private var curve = LoopCrossfade.equalPower
    var body: some View {
        if let clip = store.selectedClip,
           let track = store.document.sequence.tracks.first(where: { $0.clips.contains { $0.id == clip.id } }), track.kind == .audio {
            DisclosureGroup("Loop", isExpanded: $expanded) {
                VStack(spacing: 10) {
                    Stepper("Passes · \(passes)", value: $passes, in: 2...128)
                    HStack {
                        Text("Crossfade")
                        TextField("Seconds", value: $fade, format: .number.precision(.fractionLength(4)))
                            .textFieldStyle(.roundedBorder).accessibilityLabel("Loop crossfade seconds")
                        Text("s").foregroundStyle(.secondary)
                    }
                    Picker("Curve", selection: $curve) { ForEach(LoopCrossfade.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                        .disabled(fade == 0)
                    if fade > 0, !clip.volume.points.isEmpty {
                        Text("Set crossfade to 0 to keep volume points.").font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Create Loop") {
                        do {
                            let candidate = try AudioLoopEditing.repeating(clipID: clip.id, count: passes,
                                crossfade: store.time(fade, audio: true), curve: curve, in: store.document)
                            store.replace(candidate)
                        } catch { store.error = error.localizedDescription }
                    }.disabled(!fade.isFinite || fade < 0 || fade > clip.duration.seconds / 2 ||
                               (fade > 0 && !clip.volume.points.isEmpty) || store.placementProposal != nil || track.isLocked)
                }.padding(.top, 8)
            }
        }
    }
}
