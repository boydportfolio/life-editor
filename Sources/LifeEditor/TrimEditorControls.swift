import SwiftUI
import LifeCore

/// A draft keeps handle movement separate from the document's undo history.
struct ClipTrimDraft: Equatable {
    var lower: Double
    var upper: Double
    var start: Double
    var end: Double
    var minimum: Double

    init(clip: Clip, asset: MediaAsset?, frame: Double) {
        minimum = min(clip.duration.seconds, frame)
        start = clip.start.seconds
        end = clip.end.seconds
        lower = start
        upper = end
        if let asset, asset.kind != .image, clip.freezeFrame == nil, clip.speed > 0 {
            let sourceLower = max(0, start - clip.sourceStart.seconds / clip.speed)
            let sourceUpper = start + (asset.duration.seconds - clip.sourceStart.seconds) / clip.speed
            // Round source handles inward so Apply cannot round beyond recording.
            lower = min(start, ceil(sourceLower / frame - 0.00000001) * frame)
            upper = max(end, floor(sourceUpper / frame + 0.00000001) * frame)
        }
    }
    mutating func setStart(_ value: Double) { start = max(lower, min(end - minimum, value)) }
    mutating func setEnd(_ value: Double) { end = min(upper, max(start + minimum, value)) }
}

struct TrimEditorControls: View {
    @ObservedObject var store: EditorStore
    @State private var draft: ClipTrimDraft?
    @State private var ripple = false
    private let tint = Color(red:0.54, green:0.82, blue:0.74)
    private var locked: Bool {
        store.document.sequence.tracks.contains { $0.isLocked && $0.clips.contains { $0.id == store.selection } }
    }
    var body: some View {
        VStack(alignment:.leading, spacing:18) {
            Text("Keep the part you love").font(.title3.weight(.semibold))
            Text("Drag either handle to choose where this clip starts and ends.").foregroundStyle(.secondary).fixedSize(horizontal:false, vertical:true)
            if let draft {
                HStack {
                    timeLabel("Start", draft.start)
                    Spacer()
                    timeLabel("End", draft.end)
                }
                range(draft).frame(height:68)
                HStack {
                    action("Start here", "arrow.right.to.line") { updateStart(store.playhead) }
                        .disabled(store.playhead < draft.lower || store.playhead > draft.end - draft.minimum)
                    action("End here", "arrow.left.to.line") { updateEnd(store.playhead) }
                        .disabled(store.playhead < draft.start + draft.minimum || store.playhead > draft.upper)
                }
                Text("Move the playhead to a moment, then use Start here or End here.").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Image(systemName:"clock").foregroundStyle(tint)
                    Text(String(format:"%.2f seconds kept", draft.end - draft.start)).monospacedDigit()
                    Spacer()
                }.padding(12).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:12))
                Button { ripple.toggle() } label: {
                    HStack {
                        Image(systemName:ripple ? "checkmark.circle.fill":"circle")
                        VStack(alignment:.leading,spacing:3) {
                            Text("Close the gap").fontWeight(.medium)
                            Text("Move later clips with this trim").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }.padding(12).background(ripple ? tint.opacity(0.15):.white.opacity(0.05),in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).accessibilityValue(ripple ? "On":"Off")
                HStack {
                    action("Reset", "arrow.counterclockwise", action:reset)
                    Button(action:apply) {
                        Text(ripple ? "Preview trim":"Apply trim").fontWeight(.semibold).frame(maxWidth:.infinity).padding(.vertical,13)
                            .background(tint,in:RoundedRectangle(cornerRadius:12)).foregroundStyle(.black)
                    }.buttonStyle(.plain).disabled(!changed)
                }
                if locked { Label("Unlock this track to trim",systemImage:"lock.fill").foregroundStyle(.secondary) }
            }
        }
        .disabled(locked || store.placementProposal != nil)
        .onAppear(perform:reset)
        .onDisappear { store.trimFramePreview=nil }
        .onChange(of:store.selectedClip) { _,_ in reset() }
    }
    private var changed: Bool {
        guard let draft, let clip=store.selectedClip else { return false }
        return abs(draft.start-clip.start.seconds)>0.000001 || abs(draft.end-clip.end.seconds)>0.000001
    }
    private func timeLabel(_ title:String,_ seconds:Double)->some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(String(format:"%.2f s",seconds)).font(.system(.body,design:.monospaced).weight(.semibold))
        }
    }
    private func action(_ title:String,_ symbol:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            VStack(spacing:7) { Image(systemName:symbol).font(.title3);Text(title).font(.caption.weight(.medium)) }
                .frame(maxWidth:.infinity).padding(.vertical,12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
    private func range(_ value:ClipTrimDraft)->some View {
        GeometryReader { geometry in
            let width=max(1,geometry.size.width-32)
            let span=max(value.minimum,value.upper-value.lower)
            let left=16+(value.start-value.lower)/span*width
            let right=16+(value.end-value.lower)/span*width
            ZStack(alignment:.leading) {
                RoundedRectangle(cornerRadius:12).fill(.white.opacity(0.06))
                HStack(spacing:4) { ForEach(0..<24,id:\.self) { _ in RoundedRectangle(cornerRadius:2).fill(.white.opacity(0.08)) } }.padding(12)
                Rectangle().fill(tint.opacity(0.23)).frame(width:max(1,right-left),height:58).offset(x:left)
                RoundedRectangle(cornerRadius:4).stroke(tint,lineWidth:2).frame(width:max(1,right-left),height:58).offset(x:left)
                handle("Trim start",x:left) { x in updateStart(value.lower+(x-16)/width*span) }
                handle("Trim end",x:right) { x in updateEnd(value.lower+(x-16)/width*span) }
            }.coordinateSpace(name:"trimRange")
        }
    }
    private func handle(_ title:String,x:Double,move:@escaping(Double)->Void)->some View {
        RoundedRectangle(cornerRadius:7).fill(tint).frame(width:28,height:68)
            .overlay { Capsule().fill(.black.opacity(0.65)).frame(width:3,height:22) }
            .offset(x:x-14)
            .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("trimRange")).onChanged { move($0.location.x) })
            .accessibilityElement().accessibilityLabel(title)
            .accessibilityValue(String(format:"%.2f seconds", title == "Trim start" ? draft?.start ?? 0:draft?.end ?? 0))
            .accessibilityAdjustableAction { direction in
                guard let draft else { return }
                let delta=draft.minimum*(direction == .increment ? 1:-1)
                if title == "Trim start" { updateStart(draft.start+delta) } else { updateEnd(draft.end+delta) }
            }
    }
    private func updateStart(_ seconds:Double) { draft?.setStart(seconds);preview(incoming:true) }
    private func updateEnd(_ seconds:Double) { draft?.setEnd(seconds);preview(incoming:false) }
    private func preview(incoming:Bool) {
        guard let clip=store.selectedClip,let draft else{return}
        let seconds=incoming ? draft.start:max(draft.start,draft.end-draft.minimum)
        store.seek(seconds)
        guard let asset=store.document.assets.first(where:{$0.id==clip.assetID}),asset.kind == .video,
              let source=try? clip.checkedSourceTime(at:store.time(seconds)) else {store.trimFramePreview=nil;return}
        store.trimFramePreview = .init(asset:asset,sourceTime:source,incoming:incoming)
    }
    private func reset() {
        store.trimFramePreview=nil
        guard let clip=store.selectedClip else { draft=nil;return }
        draft=ClipTrimDraft(clip:clip,asset:store.document.assets.first{$0.id==clip.assetID},frame:store.document.sequence.tracks.first{$0.clips.contains{$0.id==clip.id}}?.kind == .audio ? 1.0/48000 : store.document.sequence.settings.frameRate.frameDuration.seconds)
    }
    private func apply() {
        guard let clip=store.selectedClip,let draft,!locked else { return }
        let audio=store.document.sequence.tracks.first{$0.clips.contains{$0.id==clip.id}}?.kind == .audio
        store.trimFramePreview=nil
        let start=store.time(draft.start,audio:audio),end=store.time(draft.end,audio:audio)
        if ripple { store.previewPlacement(.rippleTrim(clipID:clip.id,start:start,end:end),title:"Trim and close gap") }
        else { store.apply(.trim(clipID:clip.id,start:start,end:end)) }
    }
}
