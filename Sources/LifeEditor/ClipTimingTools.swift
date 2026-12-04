import SwiftUI
import LifeCore

struct ClipTimingTools:View {
    @ObservedObject var store:EditorStore
    private var clip:Clip?{store.selectedClip}
    private var track:Track?{store.document.sequence.tracks.first{$0.clips.contains{$0.id==store.selection}}}
    var body:some View {
        VStack(alignment:.leading,spacing:20){
            if let clip,let track {
                EditorNumericControl(title:"Timeline start",value:Binding(get:{self.clip?.start.seconds ?? 0},set:{store.setClipStart($0)}),range:0...86400,step:store.document.sequence.settings.frameRate.frameDuration.seconds,format:"%.5f",onEditingChanged:gesture)
                if clip.assetID != nil,clip.freezeFrame == nil,let asset=store.document.assets.first(where:{$0.id==clip.assetID}),asset.kind != .image {
                    EditorNumericControl(title:"Source start",value:Binding(get:{self.clip?.sourceStart.seconds ?? 0},set:{value in
                        let current=self.clip ?? clip
                        let delta=RationalTime(value:Int64(((value-current.sourceStart.seconds)*48000).rounded()),timescale:48000)
                        store.apply(.slip(clipID:clip.id,by:delta))
                    }),range:0...max(0,asset.duration.seconds-clip.duration.seconds*clip.speed),step:store.document.sequence.settings.frameRate.frameDuration.seconds,format:"%.5f",onEditingChanged:gesture)
                }
                if clip.freezeFrame == nil,let right=track.clips.first(where:{$0.id != clip.id && $0.start==clip.end && $0.freezeFrame == nil}){
                    EditorNumericControl(title:"Roll shared cut",value:Binding(get:{self.clip?.end.seconds ?? 0},set:{store.apply(.roll(leftClipID:clip.id,rightClipID:right.id,to:store.time($0,audio:track.kind == .audio)))}),range:clip.start.seconds...right.end.seconds,step:store.document.sequence.settings.frameRate.frameDuration.seconds,format:"%.5f",onEditingChanged:gesture)
                }
                SourceExtensionControls(store:store,clip:clip)
                AudioLoopControls(store:store)
                if track.kind != .audio{Text("Freeze becomes available at the end of a video recording. Use Speed to fit the clip to an exact duration.").font(.caption).foregroundStyle(.secondary)}
            }
        }
    }
    private func gesture(_ active:Bool){if active{store.beginGesture()}else{store.endGesture()}}
}
