import SwiftUI
import LifeCore

struct TrackControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    init(store:EditorStore,expanded:Bool=false){self.store=store;_expanded=State(initialValue:expanded)}
    private var track:Track?{store.document.sequence.tracks.first{$0.clips.contains{$0.id==store.selection}}}
    var body:some View{
        if let track,let index=store.document.sequence.tracks.firstIndex(where:{$0.id==track.id}){
            VStack(alignment:.leading,spacing:14){
                VStack(spacing:10){
                    TextField("Name",text:Binding(get:{self.track?.name ?? track.name},set:{store.apply(.renameTrack(trackID:track.id,name:$0))})).textFieldStyle(.plain).padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10)).accessibilityLabel("Track name").disabled(track.isLocked)
                    if track.kind != .audio,track.kind != .adjustment {
                        Text("Blend with layers below").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6){
                            ForEach(TrackBlendMode.allCases,id:\.self){mode in
                                Button{store.setTrackBlendMode(mode,trackID:track.id)}label:{Text(mode.displayName).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,10).background((self.track?.blendMode ?? .normal) == mode ? Color.accentColor.opacity(0.2):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain).disabled(track.isLocked)
                            }
                        }
                    }
                    if !store.compatibleClipDestinationTracks.isEmpty {
                        Text("Move clip to track").font(.caption).foregroundStyle(.secondary)
                        ForEach(store.compatibleClipDestinationTracks){destination in
                            Button{store.moveSelectedClip(to:destination.id)}label:{Label(destination.name,systemImage:"rectangle.on.rectangle").frame(maxWidth:.infinity,alignment:.leading).padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain).disabled(track.isLocked || store.selectedIDs.count>1 || store.placementProposal != nil)
                        }
                    }
                    HStack{
                        Button{store.apply(.reorderTrack(trackID:track.id,to:index+1))}label:{Image(systemName:"arrow.up")}.disabled(index==store.document.sequence.tracks.count-1 || track.isLocked).help("Move track up").accessibilityLabel("Move track up")
                        Button{store.apply(.reorderTrack(trackID:track.id,to:index-1))}label:{Image(systemName:"arrow.down")}.disabled(index==0 || track.isLocked).help("Move track down").accessibilityLabel("Move track down")
                        Button{store.duplicateTrack(track.id)}label:{Image(systemName:"doc.on.doc").frame(width:28,height:28)}
                            .disabled(!store.canDuplicateTrack(track.id)).help(store.trackDuplicationUnavailableReason(track.id) ?? "Duplicate track").accessibilityLabel("Duplicate track")
                        Spacer()
                        if track.supportsAudio {
                            Button{store.toggleTrack(track.id,property:"solo")}label:{Image(systemName:track.isSoloed ? "headphones.circle.fill":"headphones.circle").frame(width:30,height:30)}
                                .buttonStyle(.plain).help(track.isSoloed ? "Unsolo track":"Solo track").accessibilityLabel(track.isSoloed ? "Unsolo track":"Solo track").accessibilityValue(track.isSoloed ? "On":"Off")
                        }
                        if track.kind != .adjustment{Button{store.toggleTrack(track.id,property:"mute")}label:{Image(systemName:track.isMuted ? "speaker.slash.fill":"speaker.wave.2")}.help("Mute track").accessibilityLabel(track.isMuted ? "Unmute track":"Mute track")}
                        Button{store.toggleTrack(track.id,property:"hide")}label:{Image(systemName:track.isHidden ? "eye.slash":"eye")}.help("Hide track").accessibilityLabel(track.isHidden ? "Show track":"Hide track")
                        Button{store.toggleTrack(track.id,property:"lock")}label:{Image(systemName:track.isLocked ? "lock.fill":"lock.open")}.help("Lock track").accessibilityLabel(track.isLocked ? "Unlock track":"Lock track")
                    }
                    Button("Delete Track",role:.destructive){
                        let alert=NSAlert();alert.messageText="Delete \(track.name)?";alert.informativeText="This removes the track and its clips.";alert.addButton(withTitle:"Delete");alert.addButton(withTitle:"Cancel")
                        if alert.runModal() == .alertFirstButtonReturn{store.apply(.removeTrack(trackID:track.id))}
                    }.disabled(track.isLocked)
                }.padding(.top,8)
            }
        }
    }
}
