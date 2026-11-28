import SwiftUI
import LifeCore

struct VideoConfigurationFields:View {
    @Binding var width:Int
    @Binding var height:Int
    @Binding var numerator:Int64
    @Binding var denominator:Int64
    @State private var resolution="custom"
    @State private var frameRate="custom"
    var body:some View {
        Picker("Resolution",selection:$resolution){
            Text("Custom").tag("custom")
            ForEach(VideoResolutionPreset.all){preset in Text(preset.label).tag(preset.id)}
        }.onChange(of:resolution){_,value in
            if let preset=VideoResolutionPreset.all.first(where:{$0.id==value}){width=preset.width;height=preset.height}
        }
        HStack {
            TextField("Width",value:$width,format:.number.grouping(.never)).accessibilityLabel("Canvas width in pixels")
            Text("×")
            TextField("Height",value:$height,format:.number.grouping(.never)).accessibilityLabel("Canvas height in pixels")
            Button{let old=width;width=height;height=old}label:{Image(systemName:"arrow.left.arrow.right")}.help("Swap width and height").accessibilityLabel("Swap width and height")
        }.textFieldStyle(.roundedBorder)
        Picker("Frame rate",selection:$frameRate){
            Text("Custom rational rate").tag("custom")
            ForEach(VideoRatePreset.all){preset in Text("\(preset.id) fps").tag(preset.id)}
        }.onChange(of:frameRate){_,value in
            if let preset=VideoRatePreset.all.first(where:{$0.id==value}){numerator=preset.numerator;denominator=preset.denominator}
        }
        HStack {
            TextField("Numerator",value:$numerator,format:.number.grouping(.never)).accessibilityLabel("Frame rate numerator")
            Text("÷")
            TextField("Denominator",value:$denominator,format:.number.grouping(.never)).accessibilityLabel("Frame rate denominator")
            if denominator>0 {Text(String(format:"%.3f fps",Double(numerator)/Double(denominator))).monospacedDigit().foregroundStyle(.secondary)}
        }.textFieldStyle(.roundedBorder)
        .onAppear{matchPresets()}
        .onChange(of:width){_,_ in matchResolution()}.onChange(of:height){_,_ in matchResolution()}
        .onChange(of:numerator){_,_ in matchRate()}.onChange(of:denominator){_,_ in matchRate()}
    }
    private func matchPresets(){matchResolution();matchRate()}
    private func matchResolution(){resolution=VideoResolutionPreset.all.first{$0.width==width && $0.height==height}?.id ?? "custom"}
    private func matchRate(){frameRate=VideoRatePreset.all.first{$0.numerator==numerator && $0.denominator==denominator}?.id ?? "custom"}
}

struct ProjectSettingsControls:View {
    @ObservedObject var store:EditorStore
    @Environment(\.dismiss) private var dismiss
    @State private var width=1920
    @State private var height=1080
    @State private var numerator:Int64=30
    @State private var denominator:Int64=1
    private var validation:String? {
        do{try VideoConfiguration.dimensions(width:width,height:height);_ = try VideoConfiguration.rate(numerator:numerator,denominator:denominator);return nil}
        catch{return error.localizedDescription}
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{Text("Project Settings").font(.headline);Spacer();Text(store.projectDisplayName).foregroundStyle(.secondary).lineLimit(1)}
            Form {
                VideoConfigurationFields(width:$width,height:$height,numerator:$numerator,denominator:$denominator)
                LabeledContent("Audio"){Text("48 kHz · stereo processing")}
            }
            Text("Changing the canvas or frame rate keeps clip times and original media. Export availability depends on the selected codec and this Mac.").font(.caption).foregroundStyle(.secondary)
            if let validation{Text(validation).font(.caption).foregroundStyle(.red)}
            HStack{Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction);Spacer();Button("Apply"){
                if store.setProjectConfiguration(width:width,height:height,numerator:numerator,denominator:denominator){dismiss()}
            }.keyboardShortcut(.defaultAction).disabled(validation != nil || store.busy || store.placementProposal != nil)}
        }.padding(24).frame(width:480)
        .onAppear{let settings=store.document.sequence.settings;width=settings.width;height=settings.height;numerator=settings.frameRate.numerator;denominator=settings.frameRate.denominator}
    }
}
