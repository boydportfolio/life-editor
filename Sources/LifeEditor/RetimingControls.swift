import SwiftUI
import AVKit
import LifeCore
import LifeMedia

/// An explicit prepare → audition → apply workflow. Preparation leaves the
/// document unchanged and edits saved recipes from their original source window.
struct RetimingControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    @State private var reverse=true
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
    private var selectedIsMedia:Bool{store.document.sequence.tracks.contains{($0.kind == .audio || $0.kind == .video) && $0.clips.contains{$0.id==store.selection}}}
    private var selectedIsVideo:Bool{store.document.sequence.tracks.contains{$0.kind == .video && $0.clips.contains{$0.id==store.selection}}}
    private var unavailable:String? {
        guard let id=store.selection else{return nil}
        guard store.placementProposal==nil,!(store.playing && store.switchArmed) else{return "Apply or cancel the placement preview and stop camera recording first."}
        do{_ = try DerivedMediaEditing.recipe(clipID:id,operation:operation,preservesPitch:reverse ? nil:preservesPitch,in:store.document);return nil}
        catch{return error.localizedDescription}
    }
    var body:some View {
        if selectedIsMedia {
            DisclosureGroup("Reverse / Speed Ramp",isExpanded:$expanded){
                if expanded { VStack(spacing:10){
                    Picker("Operation",selection:$reverse){Text("Reverse").tag(true);Text("Speed Ramp").tag(false)}.pickerStyle(.segmented).disabled(preparing)
                    if !reverse {
                        HStack{Text("Start");TextField("Rate",value:$startRate,format:.number.precision(.fractionLength(2))).textFieldStyle(.roundedBorder).accessibilityLabel("Speed ramp start rate").disabled(preparing);Text("×")}
                        HStack{Text("End");TextField("Rate",value:$endRate,format:.number.precision(.fractionLength(2))).textFieldStyle(.roundedBorder).accessibilityLabel("Speed ramp end rate").disabled(preparing);Text("×")}
                        Toggle("Preserve pitch",isOn:$preservesPitch).toggleStyle(.checkbox).disabled(preparing)
                        if !preservesPitch{Text("Varispeed · pitch changes with speed").font(.caption).foregroundStyle(.secondary)}
                    }
                    if selectedIsVideo{Text("Picture and available source audio").font(.caption).foregroundStyle(.secondary)}
                    if let unavailable{Text(unavailable).font(.caption).foregroundStyle(.secondary)}
                    if preparing {
                        ProgressView(value:progress).accessibilityLabel("Preparing retimed media")
                        Button("Cancel"){job?.cancel()}
                    }else if let prepared {
                        if prepared.kind == .video{RetimingPlayerSurface(player:audition).frame(height:150).accessibilityLabel("Prepared retiming preview")}
                        HStack{Text(String(format:"%.3f s",prepared.duration.seconds)).font(.caption).monospacedDigit();Spacer();Button("Audition"){store.stopPlayback();audition.replaceCurrentItem(with:AVPlayerItem(url:prepared.preparedURL!));audition.play()}.help("Preview the prepared media before applying")}
                        HStack{Button("Discard"){discard()};Spacer();Button("Apply",action:apply).disabled(baseline != store.document || unavailable != nil)}
                    }else{Button("Prepare",action:prepare).disabled(unavailable != nil)}
                }.padding(.top,8) }
            }
            .onAppear(perform:loadRecipe)
            .onChange(of:reverse){_,_ in job?.cancel();discard()}
            .onChange(of:startRate){_,_ in job?.cancel();discard()}
            .onChange(of:endRate){_,_ in job?.cancel();discard()}
            .onChange(of:preservesPitch){_,_ in job?.cancel();discard()}
            .onChange(of:store.selection){_,_ in job?.cancel();discard();loadRecipe()}
            .onChange(of:store.selectedClip?.assetID){_,_ in discard();loadRecipe()}
            .onChange(of:store.playing){_,playing in if playing{audition.pause()}}
            .onDisappear{job?.cancel();discard()}
        }
    }
    private func loadRecipe(){
        guard let asset=store.document.assets.first(where:{$0.id==store.selectedClip?.assetID}),let recipe=asset.derivation else{return}
        preservesPitch=recipe.preservesPitch ?? false
        switch recipe.operation{case .reverse:reverse=true;case .speedRamp(let start,let end):reverse=false;startRate=start;endRate=end}
    }
    private func discard(){
        audition.pause();audition.replaceCurrentItem(with:nil)
        if let prepared,!store.document.assets.contains(where:{$0.id==prepared.id}),let url=prepared.preparedURL{try? FileManager.default.removeItem(at:url)}
        prepared=nil;baseline=nil
    }
    private func prepare(){
        guard let id=store.selection,unavailable==nil else{return}
        discard()
        let original=store.document
        do {
            let recipe=try DerivedMediaEditing.recipe(clipID:id,operation:operation,preservesPitch:reverse ? nil:preservesPitch,in:original)
            guard let source=original.assets.first(where:{$0.id==recipe.sourceAssetID}),let duration=recipe.outputDuration else{throw DerivedMediaError.invalidOperation}
            // Detect collisions and unsupported state before spending time decoding.
            let probe=MediaAsset(url:source.url,kind:recipe.outputKind,duration:duration,preparedURL:RetimedMedia.directory.appendingPathComponent(recipe.outputKind == .video ? "candidate.mov":"candidate.wav"),derivation:recipe)
            _ = try DerivedMediaEditing.replacing(clipID:id,with:probe,in:original)
            preparing=true;progress=0;store.stopPlayback()
            job=Task{@MainActor in
                defer{preparing=false;job=nil}
                do {
                    let result=try await RetimedMedia.prepare(source:source,recipe:recipe){progress=$0}
                    guard !Task.isCancelled,store.document==original,store.selection==id,recipe.operation==operation,recipe.preservesPitch == (reverse ? nil:preservesPitch) else{
                        if let url=result.preparedURL{try? FileManager.default.removeItem(at:url)}
                        if !Task.isCancelled{store.error=DerivedMediaError.stale.localizedDescription}
                        return
                    }
                    baseline=original;prepared=result
                }catch is CancellationError{}catch{store.error=error.localizedDescription}
            }
        }catch{store.error=error.localizedDescription}
    }
    private func apply(){
        guard let prepared,let baseline,baseline==store.document,let id=store.selection else{store.error=DerivedMediaError.stale.localizedDescription;return}
        do {
            let candidate=try DerivedMediaEditing.replacing(clipID:id,with:prepared,in:baseline)
            store.replace(candidate)
            if store.document==candidate{audition.pause();audition.replaceCurrentItem(with:nil);self.prepared=nil;self.baseline=nil}
        }catch{store.error=error.localizedDescription}
    }
}

private struct RetimingPlayerSurface:NSViewRepresentable {
    let player:AVPlayer
    func makeNSView(context:Context)->AVPlayerView {let view=AVPlayerView();view.controlsStyle = .floating;view.videoGravity = .resizeAspect;view.player=player;return view}
    func updateNSView(_ view:AVPlayerView,context:Context){view.player=player}
}
