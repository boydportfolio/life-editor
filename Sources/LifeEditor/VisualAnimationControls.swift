import SwiftUI
import LifeCore

struct VisualAnimationControls:View {
    @ObservedObject var store:EditorStore
    @State private var keysExpanded=false
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Animate framing").font(.headline)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())],spacing:6){
                button("backward.end","Previous",disabled:store.adjacentVisualKey(-1)==nil){store.selectAdjacentVisualKey(-1)}
                button(store.selectedVisualKey == nil ? "diamond":"diamond.fill","Set key",disabled:store.selectedVisualLocalTime==nil){store.addVisualKeyframe()}
                    .accessibilityValue(store.selectedVisualKey == nil ? "No key at playhead":"Key at playhead")
                button("forward.end","Next",disabled:store.adjacentVisualKey(1)==nil){store.selectAdjacentVisualKey(1)}
                button("trash","Delete key",disabled:store.selectedVisualKey==nil){store.removeVisualKeyframe()}
                button("list.bullet","Choose keys",disabled:store.visibleVisualKeys.isEmpty){keysExpanded=true}
                button("checkmark.circle","Select all",disabled:store.visibleVisualKeys.isEmpty){store.selectAllVisualKeys()}
                button("doc.on.doc","Copy",disabled:store.selectedVisibleVisualKeys.isEmpty){store.copyVisualKeys()}
                button("doc.on.clipboard","Paste",disabled:store.selectedVisualLocalTime==nil){store.pasteVisualKeys()}
                button("trash","Delete selected",disabled:store.selectedVisibleVisualKeys.isEmpty){store.removeSelectedVisualKeys()}
            }
            HStack(spacing:6){
                ForEach([Interpolation.linear,.eased,.hold],id:\.rawValue){curve in
                    Button{store.setVisualKeyInterpolation(curve)}label:{
                        Text(curve == .eased ? "Ease":curve.rawValue.capitalized).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(10)
                            .background(store.selectedVisualKey?.interpolation==curve ? Color.accentColor.opacity(0.22):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain).disabled(store.selectedVisualKey==nil).accessibilityLabel("\(curve.rawValue) motion interpolation").accessibilityAddTraits(store.selectedVisualKey?.interpolation==curve ? .isSelected:[])
                }
            }
            HStack{Text("Saved motion presets").font(.caption.weight(.medium));Spacer();MotionPresetControls(store:store)}
                .padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))
            button("arrow.counterclockwise","Remove motion",disabled:store.selectedClip?.visualAnimation==nil){store.clearVisualAnimation()}
        }.popover(isPresented:$keysExpanded){
            ScrollView{VStack(spacing:8){
                ForEach(store.visibleVisualKeys,id:\.key.id){entry in
                    HStack{
                        Button{store.toggleVisualKeySelection(entry.key.id)}label:{Image(systemName:store.selectedVisualKeyIDs.contains(entry.key.id) ? "checkmark.circle.fill":"circle").frame(width:32,height:32)}.buttonStyle(.plain).accessibilityLabel("Select motion key at \(entry.local.seconds) seconds")
                        Button{if let clip=store.selectedClip{store.seek(clip.start+entry.local)}}label:{Text(String(format:"%.3f s",entry.local.seconds)).monospacedDigit()}.buttonStyle(.plain).accessibilityLabel("Go to motion key")
                        Spacer();Text(entry.key.interpolation.rawValue.capitalized).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }.padding(12)}.frame(width:280,height:min(300,CGFloat(store.visibleVisualKeys.count*40+24)))
        }.disabled(store.placementProposal != nil || store.document.sequence.tracks.contains{$0.isLocked && $0.clips.contains{$0.id==store.selection}})
    }
    private func button(_ image:String,_ title:String,disabled:Bool,action:@escaping ()->Void)->some View {
        Button(action:action){VStack(spacing:5){Image(systemName:image);Text(title).font(.caption2).lineLimit(2)}.frame(maxWidth:.infinity,minHeight:44).padding(5).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))}.buttonStyle(.plain).accessibilityLabel(title).disabled(disabled)
    }
}
