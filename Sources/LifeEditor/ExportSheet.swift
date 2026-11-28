import SwiftUI
import LifeCore
import LifeMedia

struct ExportSheet:View {
    @ObservedObject var store:EditorStore
    @Environment(\.dismiss) private var dismiss
    @State private var format=EditorPreferences.exportFormat
    @State private var resolution="project"
    @State private var width=1920
    @State private var height=1080
    @State private var rate="project"
    @State private var numerator:Int64=30
    @State private var denominator:Int64=1
    @State private var range="all"
    @State private var start=0.0
    @State private var end=0.0
    @State private var burnInCaptions=EditorPreferences.burnInCaptions
    @State private var customBitRate=EditorPreferences.videoBitRate != nil
    @State private var videoMbps=Double(EditorPreferences.videoBitRate ?? 16_000_000)/1_000_000
    @State private var audioKbps=Double(EditorPreferences.audioBitRate)/1000
    @State private var presets:[ExportPreset]=[]
    @State private var selectedPreset="custom"
    @State private var savingPreset=false
    @State private var presetName=""
    @State private var presetError:String?
    @State private var presetLoadFailed=false
    private var options:Result<ExportOptions,Error> {
        Result {
            var options=ExportOptions(format:format,burnInCaptions:burnInCaptions)
            if format.hasVideo {
                if resolution != "project"{try VideoConfiguration.dimensions(width:width,height:height,forExport:true);options.width=width;options.height=height}
                if rate != "project"{options.frameRate=try VideoConfiguration.rate(numerator:numerator,denominator:denominator)}
                if customBitRate,format != .proRes {
                    guard videoMbps.isFinite,(0.1...1000).contains(videoMbps) else{throw MediaError.invalidRange("Choose a video bitrate from 0.1 to 1,000 Mbps.")}
                    options.videoBitRate=Int((videoMbps*1_000_000).rounded())
                }
            }
            guard audioKbps.isFinite,(64...512).contains(audioKbps) else{throw MediaError.invalidRange("Choose an AAC bitrate from 64 to 512 kbps.")}
            options.audioBitRate=Int((audioKbps*1000).rounded())
            if range=="selected",let clip=store.selectedClip{options.rangeStart=clip.start;options.rangeDuration=clip.duration}
            else if range=="custom" {
                let selected=try ExportRangeConfiguration.custom(start:start,end:end,sequenceDuration:store.document.sequence.duration)
                options.rangeStart=selected.start;options.rangeDuration=selected.duration
            }
            try options.validate()
            return options
        }
    }
    private var validation:String?{if case .failure(let error)=options{return error.localizedDescription};return nil}
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{Text("Export").font(.headline);Spacer();Button{dismiss()}label:{Image(systemName:"xmark")}.buttonStyle(.plain).help("Close export").accessibilityLabel("Close export").disabled(store.exporting)}
            if store.exporting {
                ProgressView(value:store.exportProgress).accessibilityLabel("Export progress")
                HStack{Text("\(Int(store.exportProgress*100))%").monospacedDigit();Spacer();Button("Cancel"){store.cancelExport()}}
            }else{
                presetControls
                if let presetError,!savingPreset{Text(presetError).font(.caption).foregroundStyle(.secondary)}
                Form {
                    Section("Delivery") {
                        Picker("Format",selection:$format){Text("H.264 · MP4").tag(ExportFormat.h264);Text("HEVC · MP4").tag(ExportFormat.hevc);Text("ProRes · MOV").tag(ExportFormat.proRes);Text("WAV").tag(ExportFormat.wav);Text("AIFF").tag(ExportFormat.aiff);Text("M4A").tag(ExportFormat.m4a)}
                        if format.hasVideo {
                            Picker("Resolution",selection:$resolution){Text("Project canvas").tag("project");Text("Custom").tag("custom");ForEach(VideoResolutionPreset.all){preset in Text(preset.label).tag(preset.id)}}
                                .onChange(of:resolution){_,id in if let preset=VideoResolutionPreset.all.first(where:{$0.id==id}){width=preset.width;height=preset.height}}
                            if resolution=="project" {LabeledContent("Canvas"){Text("\(store.document.sequence.settings.width) × \(store.document.sequence.settings.height)").monospacedDigit()}}
                            else {HStack{TextField("Width",value:$width,format:.number.grouping(.never)).accessibilityLabel("Export width");Text("×");TextField("Height",value:$height,format:.number.grouping(.never)).accessibilityLabel("Export height");Button{let old=width;width=height;height=old;resolution="custom"}label:{Image(systemName:"arrow.left.arrow.right")}.accessibilityLabel("Swap export width and height")}}
                            Picker("Frame rate",selection:$rate){Text("Project rate").tag("project");Text("Custom rational rate").tag("custom");ForEach(VideoRatePreset.all){preset in Text("\(preset.id) fps").tag(preset.id)}}
                                .onChange(of:rate){_,id in if let preset=VideoRatePreset.all.first(where:{$0.id==id}){numerator=preset.numerator;denominator=preset.denominator}}
                            if rate=="custom" {HStack{TextField("Numerator",value:$numerator,format:.number.grouping(.never)).accessibilityLabel("Export frame rate numerator");Text("÷");TextField("Denominator",value:$denominator,format:.number.grouping(.never)).accessibilityLabel("Export frame rate denominator")}}
                            if store.document.sequence.tracks.contains(where:{$0.kind == .caption && !$0.clips.isEmpty}){Toggle("Burn in captions",isOn:$burnInCaptions)}
                        }
                    }
                    if format.hasVideo || format == .m4a {
                        Section("Encoding") {
                            if format.hasVideo && format != .proRes {
                                Toggle("Custom video bitrate",isOn:$customBitRate)
                                if customBitRate{HStack{Text("Video");TextField("Mbps",value:$videoMbps,format:.number);Text("Mbps")}}
                            }
                            Picker("AAC audio",selection:$audioKbps){ForEach([64.0,96,128,160,192,256,320,384,512],id:\.self){value in Text("\(Int(value)) kbps").tag(value)}}
                            if format.hasVideo,customBitRate,validation==nil {Text("Approximate size: \(estimatedSize)").font(.caption).foregroundStyle(.secondary)}
                        }
                    }
                    Section("Range") {
                        Picker("Export",selection:$range){Text("Whole sequence").tag("all");if store.selectedClip != nil{Text("Selected clip range").tag("selected")};Text("Custom range").tag("custom")}
                        if range=="custom" {HStack{TextField("Start seconds",value:$start,format:.number).accessibilityLabel("Export start seconds");Text("–");TextField("End seconds",value:$end,format:.number).accessibilityLabel("Export end seconds")}}
                    }
                }.formStyle(.grouped).frame(maxHeight:480)
                if let validation{Text(validation).font(.caption).foregroundStyle(.red)}
                if format.hasVideo{Text("Large canvases and high frame rates depend on codec and hardware support.").font(.caption).foregroundStyle(.secondary)}
                HStack{Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction);Spacer();Button("Export…"){
                    if case .success(let options)=options{store.beginExport(options:options)}
                }.keyboardShortcut(.defaultAction).disabled(validation != nil)}
            }
        }.padding(24).frame(width:500)
        .onAppear{let settings=store.document.sequence.settings;width=settings.width;height=settings.height;numerator=settings.frameRate.numerator;denominator=settings.frameRate.denominator;end=store.document.sequence.duration.seconds;loadPresets()}
        .onChange(of:store.exporting){was,isNow in if was && !isNow && store.error==nil{dismiss()}}
        .onChange(of:presetSignature){_,_ in
            if let selected=presets.first(where:{$0.id.uuidString==selectedPreset}),!matches(selected){selectedPreset="custom"}
        }
    }
    private var presetSignature:String {
        "\(format.rawValue)|\(resolution)|\(width)|\(height)|\(rate)|\(numerator)|\(denominator)|\(customBitRate)|\(videoMbps)|\(audioKbps)|\(burnInCaptions)"
    }
    private func matches(_ preset:ExportPreset)->Bool {
        guard audioKbps.isFinite,(64...512).contains(audioKbps),let value=try? preset.options(),value.format==format,value.burnInCaptions==burnInCaptions,value.audioBitRate==Int(audioKbps*1000) else{return false}
        if resolution=="project" {if value.width != nil || value.height != nil{return false}}
        else if value.width != width || value.height != height{return false}
        if rate=="project" {if value.frameRate != nil{return false}}
        else if value.frameRate?.numerator != numerator || value.frameRate?.denominator != denominator{return false}
        if customBitRate && format != .proRes {return videoMbps.isFinite && videoMbps>=0.1 && videoMbps<=1000 && value.videoBitRate==Int((videoMbps*1_000_000).rounded())}
        return value.videoBitRate==nil
    }
    private var presetControls:some View {
        HStack {
            Picker("Preset",selection:$selectedPreset){Text("Custom settings").tag("custom");ForEach(presets){preset in Text(preset.name).tag(preset.id.uuidString)}}
                .onChange(of:selectedPreset){_,id in if let preset=presets.first(where:{$0.id.uuidString==id}){applyPreset(preset)}}
            Button{presetError=nil;presetName="";savingPreset=true}label:{Image(systemName:"square.and.arrow.down")}.help("Save a new export preset").accessibilityLabel("Save a new export preset").disabled(validation != nil || presetLoadFailed)
                .popover(isPresented:$savingPreset){
                    VStack(alignment:.leading,spacing:12){
                        Text("Save Export Preset").font(.headline)
                        TextField("Preset name",text:$presetName).textFieldStyle(.roundedBorder).accessibilityLabel("Export preset name")
                        if let presetError{Text(presetError).font(.caption).foregroundStyle(.red)}
                        HStack{Button("Cancel"){savingPreset=false};Spacer();Button("Save",action:savePreset).disabled(presetName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
                    }.padding(16).frame(width:300)
                }
            Button(action:deletePreset){Image(systemName:"trash")}.help("Delete selected export preset").accessibilityLabel("Delete selected export preset").disabled(selectedPreset=="custom" || presetLoadFailed)
        }
    }
    private func loadPresets(){
        do{presets=try ExportPresetStore.read();presetLoadFailed=false;presetError=nil}
        catch{presetLoadFailed=true;presetError=error.localizedDescription}
    }
    private func applyPreset(_ preset:ExportPreset){
        do{
            let value=try preset.options()
            format=value.format
            resolution=value.width==nil ? "project":"custom"
            width=value.width ?? store.document.sequence.settings.width;height=value.height ?? store.document.sequence.settings.height
            rate=value.frameRate==nil ? "project":"custom"
            numerator=value.frameRate?.numerator ?? store.document.sequence.settings.frameRate.numerator
            denominator=value.frameRate?.denominator ?? store.document.sequence.settings.frameRate.denominator
            customBitRate=value.videoBitRate != nil;videoMbps=Double(value.videoBitRate ?? 16_000_000)/1_000_000
            audioKbps=Double(value.audioBitRate)/1000;burnInCaptions=value.burnInCaptions;presetError=nil
        }catch{presetError=error.localizedDescription}
    }
    private func savePreset(){
        guard !presetLoadFailed else{return}
        do{
            let preset=ExportPreset(name:presetName,options:try options.get())
            let next=presets+[preset];try ExportPresetStore.write(next)
            presets=next;selectedPreset=preset.id.uuidString;savingPreset=false;presetError=nil
        }catch{presetError=error.localizedDescription}
    }
    private func deletePreset(){
        guard !presetLoadFailed else{return}
        do{let next=presets.filter{$0.id.uuidString != selectedPreset};try ExportPresetStore.write(next);presets=next;selectedPreset="custom";presetError=nil}
        catch{presetError=error.localizedDescription}
    }
    private var estimatedSize:String {
        let seconds:Double
        if range=="custom"{seconds=end-start}else if range=="selected",let clip=store.selectedClip{seconds=clip.duration.seconds}else{seconds=store.document.sequence.duration.seconds}
        let bytes=(videoMbps*1_000_000+audioKbps*1000)*seconds/8
        return ByteCountFormatter.string(fromByteCount:Int64(min(Double(Int64.max),max(0,bytes))),countStyle:.file)
    }
}

/// Project is deliberately the default: nil dimensions retain the exact canvas.
enum ExportCanvas:String,CaseIterable {
    case project="Project",landscape="16:9",portrait="9:16",square="1:1",feed="4:5"
    func dimensions(shortEdge:Int)->(width:Int,height:Int)? {
        switch self {
        case .project:return nil
        case .landscape:return (shortEdge*16/9/2*2,shortEdge)
        case .portrait:return (shortEdge,shortEdge*16/9/2*2)
        case .square:return (shortEdge,shortEdge)
        case .feed:return (shortEdge,shortEdge*5/4/2*2)
        }
    }
}
