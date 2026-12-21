import SwiftUI
import AVKit
import LifeCore
import LifeMedia

struct SpeedToolControls: View {
    @ObservedObject var store: EditorStore
    @State private var mode: SpeedToolMode = .constant
    private var available: Bool {
        guard let clip=store.selectedClip else{return false}
        return clip.assetID != nil && clip.freezeFrame == nil && !store.selectedIsAdjustment && store.document.assets.first{$0.id==clip.assetID}?.kind != .image
    }
    var body: some View {
        if available {
            VStack(alignment:.leading,spacing:20) {
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                    ForEach(SpeedToolMode.allCases,id:\.self) { item in
                        Button { mode=item } label: {
                            Label(item.rawValue,systemImage:item.symbol).font(.caption.weight(.semibold)).frame(maxWidth:.infinity).padding(.vertical,13)
                                .background(mode == item ? Color.accentColor.opacity(0.25):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                        }.buttonStyle(.plain).accessibilityAddTraits(mode == item ? .isSelected:[])
                    }
                }
                switch mode {
                case .constant: ConstantSpeedControls(store:store)
                case .ramp: PreparedSpeedControls(store:store,reverse:false)
                case .reverse: PreparedSpeedControls(store:store,reverse:true)
                case .stretch: DurationSpeedControls(store:store)
                }
            }.onChange(of:store.selection) { _,_ in loadMode() }.onAppear(perform:loadMode)
        } else { Text("Choose a video or audio clip to change its speed.").foregroundStyle(.secondary) }
    }
    private func loadMode() {
        guard let recipe=store.document.assets.first(where:{$0.id==store.selectedClip?.assetID})?.derivation else{mode = .constant;return}
        switch recipe.operation {case .reverse:mode = .reverse;case .speedRamp:mode = .ramp}
    }
}

private enum SpeedToolMode: String,CaseIterable {
    case constant="Speed",ramp="Speed ramp",reverse="Reverse",stretch="Fit duration"
    var symbol:String {switch self {case .constant:"speedometer";case .ramp:"chart.xyaxis.line";case .reverse:"backward.end";case .stretch:"arrow.left.and.right"}}
}

private struct ConstantSpeedControls: View {
    @ObservedObject var store: EditorStore
    private let rates:[Double]=[0.1,0.25,0.5,0.75,1,1.5,2,4,8,16]
    var body:some View {
        VStack(alignment:.leading,spacing:20) {
            Text("Set the pace").font(.title3.weight(.semibold))
            EditorNumericControl(title:"Speed ×",value:Binding(get:{store.selectedClip?.speed ?? 1},set:{store.setSpeed($0)}),range:ClipSpeedLimits.range,step:0.01,format:"%.6f",onEditingChanged:gesture)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                ForEach(rates,id:\.self) { rate in
                    Button {store.setSpeed(rate)} label: {
                        Text(String(format:"%g×",rate)).font(.system(size:13,weight:.semibold)).frame(maxWidth:.infinity).padding(.vertical,12)
                            .background(abs((store.selectedClip?.speed ?? 1)-rate)<0.000001 ? Color.accentColor.opacity(0.25):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                    }.buttonStyle(.plain).accessibilityLabel("Speed \(rate) times")
                }
            }
            Button {store.editSelected{$0.preservesPitch.toggle()}} label: {
                HStack {Image(systemName:store.selectedClip?.preservesPitch == true ? "checkmark.circle.fill":"circle");Text("Keep voice pitch");Spacer()}
                    .padding(13).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
            }.buttonStyle(.plain).accessibilityValue(store.selectedClip?.preservesPitch == true ? "On":"Off")
            if let clip=store.selectedClip {
                Label(String(format:"%.3f seconds",clip.duration.seconds),systemImage:"clock").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }
    private func gesture(_ active:Bool) {if active{store.beginGesture()}else{store.endGesture()}}
}

private struct DurationSpeedControls: View {
    @ObservedObject var store:EditorStore
    @State private var seconds=1.0
    private var durationRange:ClosedRange<Double> {
        let sourceSeconds=(store.selectedClip?.duration.seconds ?? 1)*(store.selectedClip?.speed ?? 1)
        let minimum=max(0.000001,sourceSeconds/ClipSpeedLimits.range.upperBound)
        let maximum=max(minimum,min(86400,sourceSeconds/ClipSpeedLimits.range.lowerBound))
        return minimum...maximum
    }
    private var proposal:Result<SourceStretchProposal,Error> {
        Result {
            guard let id=store.selection,seconds.isFinite,seconds>0,seconds<=86400 else{throw SourceStretchError.invalidDuration}
            return try SourceStretchEditing.proposal(clipID:id,duration:.init(value:Int64((seconds*48000).rounded()),timescale:48000),in:store.document)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:20) {
            Text("Fit a time slot").font(.title3.weight(.semibold))
            EditorNumericControl(title:"Duration · seconds",value:$seconds,range:durationRange,step:0.1,format:"%.5f")
            switch proposal {
            case .success(let candidate):
                Text(String(format:"%.6f× speed · %.5f s",candidate.speed,candidate.duration.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                speedAction("Apply duration",symbol:"checkmark") {store.stretchSelected(to:seconds)}
            case .failure(let error):Text(error.localizedDescription).font(.caption).foregroundStyle(.secondary)
            }
        }.onAppear{seconds=store.selectedClip?.duration.seconds ?? 1}
            .onChange(of:store.selection){_,_ in seconds=store.selectedClip?.duration.seconds ?? 1}
    }
}

/// Preparing an intermediate is explicit and leaves the document untouched until Apply.
private struct PreparedSpeedControls:View {
    @ObservedObject var store:EditorStore
    let reverse:Bool
    @State private var startRate=1.0
    @State private var endRate=2.0
    @State private var preservesPitch=false
    @State private var preparing=false
    @State private var progress=0.0
    @State private var prepared:MediaAsset?
    @State private var baseline:ProjectDocument?
    @State private var job:Task<Void,Never>?
    @State private var audition=AVPlayer()
    private var operation:AudioRetimingOperation{reverse ? .reverse:.speedRamp(startRate:startRate,endRate:endRate)}
    private var unavailable:String? {
        guard let id=store.selection else{return "Choose a clip first."}
        guard store.placementProposal==nil,!(store.playing && store.switchArmed) else{return "Finish placement or camera recording first."}
        do {_ = try DerivedMediaEditing.recipe(clipID:id,operation:operation,preservesPitch:reverse ? nil:preservesPitch,in:store.document);return nil}
        catch{return error.localizedDescription}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            Text(reverse ? "Play it backwards":"Ease into a new speed").font(.title3.weight(.semibold))
            if !reverse {
                rampGraph.frame(height:70)
                EditorNumericControl(title:"Start speed ×",value:$startRate,range:0.25...4,step:0.01,format:"%.4f").disabled(preparing)
                EditorNumericControl(title:"End speed ×",value:$endRate,range:0.25...4,step:0.01,format:"%.4f").disabled(preparing)
                HStack(spacing:8) {
                    rampPreset("Speed up",start:0.5,end:2)
                    rampPreset("Slow down",start:2,end:0.5)
                    rampPreset("Swap",start:endRate,end:startRate)
                }.disabled(preparing)
                Button{preservesPitch.toggle()}label:{
                    HStack {Image(systemName:preservesPitch ? "checkmark.circle.fill":"circle");Text("Keep voice pitch");Spacer()}.padding(12).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).disabled(preparing).accessibilityValue(preservesPitch ? "On":"Off")
                Text("Ramp range: 0.25×–4×").font(.caption).foregroundStyle(.secondary)
            }
            if let unavailable {Text(unavailable).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
            if preparing {
                ProgressView(value:progress).accessibilityLabel("Preparing retimed media")
                speedAction("Cancel",symbol:"xmark") {job?.cancel()}
            } else if let prepared {
                if prepared.kind == .video {SpeedPreviewSurface(player:audition).frame(height:140).clipShape(RoundedRectangle(cornerRadius:12))}
                Label(String(format:"%.3f seconds",prepared.duration.seconds),systemImage:"clock").font(.caption.monospacedDigit())
                speedAction("Play preview",symbol:"play.fill") {
                    guard let url=prepared.preparedURL else{return}
                    store.stopPlayback();audition.replaceCurrentItem(with:AVPlayerItem(url:url));audition.play()
                }
                HStack {
                    speedAction("Discard",symbol:"xmark",action:discard)
                    speedAction("Apply",symbol:"checkmark",action:apply).disabled(baseline != store.document || unavailable != nil)
                }
            } else {speedAction(reverse ? "Prepare reverse":"Prepare ramp",symbol:"wand.and.stars",action:prepare).disabled(unavailable != nil)}
        }
        .onAppear(perform:loadRecipe)
        .onChange(of:startRate){_,_ in job?.cancel();discard()}
        .onChange(of:endRate){_,_ in job?.cancel();discard()}
        .onChange(of:preservesPitch){_,_ in job?.cancel();discard()}
        .onChange(of:store.selection){_,_ in job?.cancel();discard();loadRecipe()}
        .onChange(of:store.selectedClip?.assetID){_,_ in discard();loadRecipe()}
        .onChange(of:store.playing){_,playing in if playing{audition.pause()}}
        .onDisappear{job?.cancel();discard()}
        .id(reverse)
    }
    private var rampGraph:some View {
        GeometryReader { geometry in
            ZStack {
                RoundedRectangle(cornerRadius:12).fill(.white.opacity(0.05))
                Path {path in
                    path.move(to:.init(x:12,y:geometry.size.height-10-(startRate/4)*(geometry.size.height-20)))
                    path.addLine(to:.init(x:geometry.size.width-12,y:geometry.size.height-10-(endRate/4)*(geometry.size.height-20)))
                }.stroke(Color.accentColor,style:StrokeStyle(lineWidth:3,lineCap:.round))
            }
        }.accessibilityLabel("Linear speed ramp from \(startRate) to \(endRate) times")
    }
    private func rampPreset(_ title:String,start:Double,end:Double)->some View {
        Button {startRate=start;endRate=end} label:{Text(title).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(.vertical,12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
    }
    private func loadRecipe() {
        guard let recipe=store.document.assets.first(where:{$0.id==store.selectedClip?.assetID})?.derivation else{return}
        preservesPitch=recipe.preservesPitch ?? false
        if case .speedRamp(let start,let end)=recipe.operation {startRate=start;endRate=end}
    }
    private func discard() {
        audition.pause();audition.replaceCurrentItem(with:nil)
        if let prepared,!store.document.assets.contains(where:{$0.id==prepared.id}),let url=prepared.preparedURL{try? FileManager.default.removeItem(at:url)}
        prepared=nil;baseline=nil
    }
    private func prepare() {
        guard let id=store.selection,unavailable==nil else{return}
        discard()
        let original=store.document
        do {
            let recipe=try DerivedMediaEditing.recipe(clipID:id,operation:operation,preservesPitch:reverse ? nil:preservesPitch,in:original)
            guard let source=original.assets.first(where:{$0.id==recipe.sourceAssetID}),let duration=recipe.outputDuration else{throw DerivedMediaError.invalidOperation}
            let probe=MediaAsset(url:source.url,kind:recipe.outputKind,duration:duration,preparedURL:RetimedMedia.directory.appendingPathComponent(recipe.outputKind == .video ? "candidate.mov":"candidate.wav"),derivation:recipe)
            _ = try DerivedMediaEditing.replacing(clipID:id,with:probe,in:original)
            preparing=true;progress=0;store.stopPlayback()
            job=Task{@MainActor in
                defer{preparing=false;job=nil}
                do {
                    let result=try await RetimedMedia.prepare(source:source,recipe:recipe){progress=$0}
                    guard !Task.isCancelled,store.document==original,store.selection==id,recipe.operation==operation,recipe.preservesPitch == (reverse ? nil:preservesPitch) else {
                        if let url=result.preparedURL{try? FileManager.default.removeItem(at:url)}
                        if !Task.isCancelled{store.error=DerivedMediaError.stale.localizedDescription};return
                    }
                    baseline=original;prepared=result
                }catch is CancellationError{}catch{store.error=error.localizedDescription}
            }
        }catch{store.error=error.localizedDescription}
    }
    private func apply() {
        guard let prepared,let baseline,baseline==store.document,let id=store.selection else{store.error=DerivedMediaError.stale.localizedDescription;return}
        do {
            let candidate=try DerivedMediaEditing.replacing(clipID:id,with:prepared,in:baseline)
            store.replace(candidate)
            if store.document==candidate{audition.pause();audition.replaceCurrentItem(with:nil);self.prepared=nil;self.baseline=nil}
        }catch{store.error=error.localizedDescription}
    }
}

private struct SpeedPreviewSurface:NSViewRepresentable {
    let player:AVPlayer
    func makeNSView(context:Context)->AVPlayerView {let view=AVPlayerView();view.controlsStyle = .floating;view.videoGravity = .resizeAspect;view.player=player;return view}
    func updateNSView(_ view:AVPlayerView,context:Context){view.player=player}
}

@MainActor private func speedAction(_ title:String,symbol:String,action:@escaping()->Void)->some View {
    Button(action:action) {Label(title,systemImage:symbol).font(.caption.weight(.semibold)).frame(maxWidth:.infinity).padding(13).background(.white.opacity(0.08),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
}
