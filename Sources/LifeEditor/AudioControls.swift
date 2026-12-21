import SwiftUI
import LifeCore

struct AudioControls:View {
    @ObservedObject var store:EditorStore
    private func binding(_ path:WritableKeyPath<AudioSettings,Double>)->Binding<Double>{
        Binding(get:{(store.selectedClip?.audio ?? AudioSettings())[keyPath:path]},set:{value in store.editAudio{$0[keyPath:path]=value}})
    }
    private func control(_ label:String,_ path:WritableKeyPath<AudioSettings,Double>,_ range:ClosedRange<Double>)->some View{
        VStack(spacing:4){
            HStack{Text(label);Spacer();Text(String(format:"%.1f",binding(path).wrappedValue)).monospacedDigit()}
            Slider(value:binding(path),in:range,onEditingChanged:{active in if active{store.beginGesture()}else{store.endGesture()}}).accessibilityLabel(label)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            MasterAudioControls(store:store)
            MasterLimiterControls(store:store)
            HStack{
                if store.measuringAudio{ProgressView().controlSize(.small);Button("Cancel",action:store.cancelAudioMeasurement)}
                else{Button("Measure",action:store.measureAudio).help("Measure sequence audio")}
                Spacer()
                if let value=store.audioMeasurement {Text(value.peakDBFS.isFinite ? String(format:"%.1f dBFS",value.peakDBFS):"−∞ dBFS").foregroundStyle(value.peakDBFS>=0 ? .red:.secondary).monospacedDigit().accessibilityLabel("Sequence sample peak")}
            }
            if let value=store.audioMeasurement,let loudness=value.loudnessLUFS {Text(loudness.isFinite ? String(format:"%.1f LUFS",loudness):"−∞ LUFS").monospacedDigit().accessibilityLabel("Integrated loudness")}
            if let peak=store.audioMeasurement?.truePeakDBTP {Text(peak.isFinite ? String(format:"%.1f dBTP",peak):"−∞ dBTP").monospacedDigit().foregroundStyle(peak>=0 ? .red:.secondary).accessibilityLabel("Sequence oversampled true peak")}
            HStack{
                Text("Mix").help("Mixed project sample peaks, before device volume")
                Spacer()
                if store.playbackMeterUnavailable{Image(systemName:"exclamationmark.triangle").help("Mix metering unavailable").accessibilityLabel("Mix metering unavailable")}
                if store.playbackMeterClipped{Button("CLIP"){store.playbackMeterClipped=false}.buttonStyle(.borderless).foregroundStyle(.red).help("Reset clipping indicator").accessibilityLabel("Reset mix clipping indicator")}
            }
            meterBar("L",store.playbackMeter?.frame.leftDBFS ?? .nan)
            meterBar("R",store.playbackMeter?.frame.rightDBFS ?? .nan)
            if store.selectedClip?.assetID != nil {
                Divider()
                Button("Normalize…",action:store.suggestNormalization).disabled(store.measuringAudio).help("Preview peak normalization to −1 dBFS")
                if let suggestion=store.normalization,suggestion.clipID==store.selection{
                    HStack{Text(String(format:"%+.1f dB",suggestion.gainAdjustmentDB)).monospacedDigit();Spacer();Button("Apply",action:store.applyNormalization)}
                    if suggestion.limitedByHeadroom{Text("Gain limit").foregroundStyle(.secondary)}
                }
                control("Gain · dB",\.gainDB,-96...24)
                control("Pan",\.pan,-1...1)
                Picker("Channels",selection:Binding(get:{store.selectedClip?.audio?.channels ?? .stereo},set:{value in store.editAudio{$0.channels=value}})){
                    ForEach(AudioChannelMode.allCases,id:\.self){Text($0.rawValue.capitalized).tag($0)}
                }
                control("Low · dB",\.eqLowDB,-18...18)
                control("Mid · dB",\.eqMidDB,-18...18)
                control("High · dB",\.eqHighDB,-18...18)
                Toggle("Clip limiter",isOn:Binding(get:{store.selectedClip?.audio?.limiterEnabled ?? false},set:{value in store.editAudio{$0.limiterEnabled=value}}))
                if store.selectedClip?.audio?.limiterEnabled == true{control("Ceiling · dBFS",\.limiterCeilingDB,-12...0)}
                Button("Reset Audio"){store.editSelected{$0.audio=nil}}
            }
        }.font(.system(size:12)).onAppear{store.setPlaybackMeterVisible(true)}.onDisappear{store.setPlaybackMeterVisible(false)}
    }
    private func meterBar(_ label:String,_ db:Double)->some View{
        HStack{Text(label).frame(width:12);GeometryReader{geometry in
            ZStack(alignment:.leading){Capsule().fill(.white.opacity(0.08));Capsule().fill(db>=0 ? Color.red:Color.accentColor).frame(width:geometry.size.width*(db.isFinite ? min(1,max(0,(db+60)/60)):0))}
        }.frame(height:6);Text(db.isNaN ? "—":(db.isFinite ? String(format:"%.1f",db):"−∞")).monospacedDigit().frame(width:36)}.accessibilityElement(children:.ignore).help("Mix sample peak · dBFS").accessibilityLabel(label == "L" ? "Mix left sample peak":"Mix right sample peak").accessibilityValue(db.isNaN ? "Unavailable":(db.isFinite ? String(format:"%.1f decibels",db):"Silence"))
    }
}

private struct MasterAudioControls:View {
    @ObservedObject var store:EditorStore
    @State private var showLoudness=false
    @State private var target = -14.0
    @State private var peakCeiling = -1.0
    @State private var preserveHeadroom=true
    @State private var measuring=false
    @State private var progress=0.0
    @State private var suggestion:MasterLoudnessSuggestion?
    @State private var baseline:ProjectDocument?
    @State private var job:Task<Void,Never>?
    @State private var message:String?
    private var editable:Bool {store.placementProposal==nil && !(store.playing && store.switchArmed)}
    var body:some View {
        VStack(spacing:6){
            HStack {
                Text("Master")
                Spacer()
                TextField("dB",value:Binding(get:{store.masterGainDB},set:{store.setMasterGain($0)}),format:.number.precision(.fractionLength(1)))
                    .textFieldStyle(.roundedBorder).frame(width:60).accessibilityLabel("Master output attenuation in decibels")
                Text("dB").foregroundStyle(.secondary)
                Button{showLoudness=true}label:{Image(systemName:"waveform.path").frame(width:26,height:26)}
                    .buttonStyle(.plain).help("Match master loudness").accessibilityLabel("Match master loudness")
                Button{store.setMasterGain(0)}label:{Image(systemName:"arrow.counterclockwise").frame(width:26,height:26)}
                    .buttonStyle(.plain).help("Reset master gain to unity").accessibilityLabel("Reset master gain")
            }
            Slider(value:Binding(get:{store.masterGainDB},set:{store.setMasterGain($0)}),in:MasterAudio.gainRange,onEditingChanged:{active in if active{store.beginGesture()}else{store.endGesture()}})
                .accessibilityLabel("Master output attenuation")
        }.disabled(!editable)
            .popover(isPresented:$showLoudness){loudnessPopover}
            .onChange(of:showLoudness){_,presented in if !presented{cancel()}}
            .onChange(of:store.document){_,_ in cancel();suggestion=nil;baseline=nil}
            .onDisappear{cancel()}
    }
    private var loudnessPopover:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Master Loudness").font(.headline);Spacer();Button{showLoudness=false;cancel()}label:{Image(systemName:"xmark")}.buttonStyle(.plain).accessibilityLabel("Close master loudness")}
            HStack{Text("Target");Spacer();Picker("Loudness target",selection:$target){ForEach([-9.0,-14,-16,-18,-20,-23,-24],id:\.self){Text("\(Int($0)) LUFS").tag($0)}}.labelsHidden().frame(width:130)}
            Toggle("Preserve true-peak headroom",isOn:$preserveHeadroom)
            if preserveHeadroom {HStack{Text("Ceiling");Spacer();Picker("True-peak ceiling",selection:$peakCeiling){ForEach([-0.1,-1.0,-2,-3,-6],id:\.self){Text(String(format:"%.1f dBTP",$0)).tag($0)}}.labelsHidden().frame(width:130)}}
            Text("Saved attenuation · −60 to 0 dB. Four-times oversampled peak estimate; encoded files may peak differently.").font(.caption).foregroundStyle(.secondary)
            if measuring {ProgressView(value:progress);Button("Cancel",action:cancel)}
            else if let suggestion {
                LabeledContent("Master"){Text(String(format:"%.1f dB",suggestion.resultingGainDB)).monospacedDigit()}
                LabeledContent(store.document.sequence.settings.masterLimiter?.isEnabled == true ? "Verified loudness":"Expected loudness"){Text(String(format:"%.1f LUFS",suggestion.expectedLUFS)).monospacedDigit()}
                LabeledContent("Expected sample peak"){Text(String(format:"%.1f dBFS",suggestion.expectedPeakDBFS)).monospacedDigit().foregroundStyle(suggestion.expectedPeakDBFS>=0 ? .red:.primary)}
                if let peak=suggestion.expectedTruePeakDBTP {LabeledContent("Expected true peak"){Text(String(format:"%.1f dBTP",peak)).monospacedDigit()}}
                if suggestion.limitedByGainRange {Text("Target exceeds the available master gain range.").font(.caption).foregroundStyle(.secondary)}
                if suggestion.limitedByPeak {Text("Peak headroom limits the loudness change.").font(.caption).foregroundStyle(.secondary)}
                if suggestion.exceedsPeakCeiling {Text("This gain exceeds the requested true-peak ceiling.").font(.caption).foregroundStyle(.orange)}
                HStack{Button("Measure Again",action:measure);Spacer();Button("Apply"){
                    guard let baseline else{return}
                    if store.applyMasterLoudness(suggestion,baseline:baseline){self.suggestion=nil;self.baseline=nil;showLoudness=false}
                }.disabled(!editable || baseline != store.document || suggestion.exceedsPeakCeiling)}
            }else{Button("Measure Mix",action:measure).disabled(!editable || store.document.sequence.duration == .zero)}
            if let message{Text(message).font(.caption).foregroundStyle(.secondary)}
        }.padding(16).frame(width:340)
            .onChange(of:target){_,_ in invalidate()}
            .onChange(of:peakCeiling){_,_ in invalidate()}
            .onChange(of:preserveHeadroom){_,_ in invalidate()}
    }
    private func cancel(){job?.cancel();job=nil;measuring=false}
    private func invalidate(){cancel();suggestion=nil;baseline=nil;message=nil}
    private func measure(){
        invalidate()
        let snapshot=ProjectSnapshot(document:store.document),requestedTarget=target,requestedCeiling=peakCeiling,requestedHeadroom=preserveHeadroom
        measuring=true;progress=0
        job=Task{@MainActor in
            defer{if !Task.isCancelled{measuring=false;job=nil}}
            do {
                let verifiesLimiter=snapshot.document.sequence.settings.masterLimiter?.isEnabled == true
                var linearDocument=snapshot.document
                linearDocument.sequence.settings.masterLimiter=nil
                let measurement=try await store.media.measure(ProjectSnapshot(document:linearDocument),
                                                              progress:{progress=$0*(verifiesLimiter ? 0.5:1)})
                try Task.checkCancellation()
                guard store.document==snapshot.document else{throw MasterAudioError.stale}
                var result=try MasterAudio.loudnessSuggestion(measurement:measurement,currentGainDB:MasterAudio.gainDB(in:snapshot.document.sequence.settings),targetLUFS:requestedTarget,preserveHeadroom:requestedHeadroom,peakCeilingDBFS:requestedCeiling)
                if verifiesLimiter {
                    let candidate=try MasterAudio.settingGain(result.resultingGainDB,in:snapshot.document)
                    let verified=try await store.media.measure(ProjectSnapshot(document:candidate),progress:{progress=0.5+0.5*$0})
                    try Task.checkCancellation()
                    guard store.document==snapshot.document else{throw MasterAudioError.stale}
                    result=try result.verified(using:verified)
                }
                baseline=snapshot.document;suggestion=result
            }catch is CancellationError{}catch{message=error.localizedDescription}
        }
    }
}
