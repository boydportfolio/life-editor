import SwiftUI
import LifeCore

extension EditorStore {
    func setSelectedChromaKey(_ settings:ChromaKeySettings?) {
        guard !terminating,selectedAcceptsMask else{return}
        guard settings?.isValid ?? true else{error="Use chroma key values between 0% and 100% and an opaque, visibly colored custom sample.";return}
        editSelected{$0.chromaKey=settings}
    }
    func setSelectedCustomKeyColor(_ color:RGBAColor,clipID:UUID) {
        guard selection==clipID,selectedClip?.chromaKey?.color == .custom else{return}
        guard ChromaKeySettings.acceptsCustomColor(color) else{
            error="Choose an opaque, visibly colored key sample. Black, gray, white and transparent samples cannot define a chroma key.";return
        }
        var settings=selectedClip!.chromaKey!;settings.customColor=color
        setSelectedChromaKey(settings)
    }
}

struct ChromaKeyControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded:Bool
    init(store:EditorStore,expanded:Bool=false){self.store=store;_expanded=State(initialValue:expanded)}
    var body:some View {
        if store.selectedAcceptsMask,let clipID=store.selection {
            DisclosureGroup("Chroma key",isExpanded:$expanded){
                VStack(spacing:8){
                    HStack {
                        Toggle("Enabled",isOn:Binding(get:{store.selectedClip?.chromaKey?.isEnabled ?? false},set:{value in update{$0.isEnabled=value}})).toggleStyle(.checkbox)
                        Spacer()
                        Picker("Key color",selection:Binding(get:{store.selectedClip?.chromaKey?.color ?? .green},set:{value in update{
                            $0.color=value
                            if value == .custom,$0.customColor==nil{$0.customColor = .init(red:0,green:1,blue:0)}
                        }})){
                            Text("Green").tag(ChromaKeySettings.KeyColor.green);Text("Blue").tag(ChromaKeySettings.KeyColor.blue);Text("Custom").tag(ChromaKeySettings.KeyColor.custom)
                        }.labelsHidden().accessibilityLabel("Chroma key color").frame(maxWidth:100)
                    }
                    if store.selectedClip?.chromaKey != nil {
                        if store.selectedClip?.chromaKey?.color == .custom {
                            SharedColorPicker(label:"Sample",color:Binding(get:{store.selectedClip?.chromaKey?.customColor ?? .init(red:0,green:1,blue:0)},set:{store.setSelectedCustomKeyColor($0,clipID:clipID)}),store:store)
                        }
                        slider("Tolerance",\.tolerance)
                        slider("Softness",\.softness)
                        slider("Spill",\.spill)
                        HStack{Button("Reset"){store.setSelectedChromaKey(.init())};Spacer();Button{store.setSelectedChromaKey(nil)}label:{Image(systemName:"trash").frame(width:24,height:24)}.help("Remove chroma key").accessibilityLabel("Remove chroma key")}
                    }
                }.padding(.top,8)
            }
        }
    }
    private func update(_ change:(inout ChromaKeySettings)->Void){var settings=store.selectedClip?.chromaKey ?? .init();change(&settings);store.setSelectedChromaKey(settings)}
    private func slider(_ title:String,_ key:WritableKeyPath<ChromaKeySettings,Double>)->some View {
        VStack(spacing:3){
            HStack{Text(title);Spacer();Text(String(format:"%.0f%%",(store.selectedClip?.chromaKey?[keyPath:key] ?? 0)*100)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
            Slider(value:Binding(get:{store.selectedClip?.chromaKey?[keyPath:key] ?? 0},set:{value in update{$0[keyPath:key]=value}}),in:0...1,onEditingChanged:{active in if active{store.beginGesture()}else{store.endGesture()}}).accessibilityLabel("Chroma key \(title)")
        }
    }
}
