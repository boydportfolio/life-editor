import SwiftUI
import LifeCore

extension EditorStore {
    func removeSelectedLoopFade() {
        guard selectedClip?.loopFade != nil,placementProposal==nil,!(playing && switchArmed) else{return}
        editSelected{$0.loopFade=nil}
    }
}

struct AudioLoopControls: View {
    @ObservedObject var store: EditorStore
    @State private var expanded = false
    @State private var passes = 4
    @State private var fade = 0.05
    @State private var curve = LoopCrossfade.equalPower
    var body: some View {
        if let clip = store.selectedClip,
           let track = store.document.sequence.tracks.first(where: { $0.clips.contains { $0.id == clip.id } }), track.kind == .audio {
            VStack(alignment:.leading,spacing:12) {
                Text("Loop audio").font(.headline)
                VStack(spacing: 10) {
                    if clip.loopFade != nil {
                        HStack {
                            Label("Loop fade",systemImage:"waveform.path").font(.caption)
                            Spacer()
                            Button("Remove",action:store.removeSelectedLoopFade)
                                .help("Remove the separate loop fade; keep authored volume points")
                                .accessibilityLabel("Remove loop fade")
                                .disabled(track.isLocked || store.placementProposal != nil)
                        }
                    }
                    EditorNumericControl(title:"Repeats",value:Binding(get:{Double(passes)},set:{passes=Int($0.rounded())}),range:2...128,step:1,format:"%.0f")
                    EditorNumericControl(title:"Crossfade seconds",value:$fade,range:0...max(0,clip.duration.seconds/2),step:0.01,format:"%.4f")
                    HStack{ForEach(LoopCrossfade.allCases,id:\.self){option in
                        Button{curve=option}label:{Text(option.rawValue).font(.caption.weight(.medium)).padding(10).background(curve == option ? Color.accentColor.opacity(0.2):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
                    }}.disabled(fade == 0)
                    Button("Create Loop") {
                        do {
                            let candidate = try AudioLoopEditing.repeating(clipID: clip.id, count: passes,
                                crossfade: store.time(fade, audio: true), curve: curve, in: store.document)
                            store.replace(candidate)
                        } catch { store.error = error.localizedDescription }
                    }.disabled(!fade.isFinite || fade < 0 || fade > clip.duration.seconds / 2 ||
                               clip.loopFade != nil || store.placementProposal != nil || track.isLocked)
                        .help(clip.loopFade == nil ? "Repeat with crossfades while preserving volume automation":"Remove this loop fade before creating another loop")
                }.padding(.top, 8)
            }
        }
    }
}
