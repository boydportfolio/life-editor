import SwiftUI
import LifeCore

extension EditorStore {
    func setSelectedChromaKey(_ settings:ChromaKeySettings?) {
        guard !terminating,selectedAcceptsMask else{return}
        guard settings?.isValid ?? true else{error="Use chroma key values between 0% and 100%.";return}
        editSelected{$0.chromaKey=settings}
    }
}

struct ChromaKeyControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded:Bool
    init(store:EditorStore,expanded:Bool=false){self.store=store;_expanded=State(initialValue:expanded)}
    var body:some View {
        if store.selectedAcceptsMask {
            DisclosureGroup("Chroma key",isExpanded:$expanded){
                VStack(spacing:8){
                    HStack {
                        Toggle("Enabled",isOn:Binding(get:{store.selectedClip?.chromaKey?.isEnabled ?? false},set:{value in update{$0.isEnabled=value}})).toggleStyle(.checkbox)
                        Spacer()
                        Picker("Key color",selection:Binding(get:{store.selectedClip?.chromaKey?.color ?? .green},set:{value in update{$0.color=value}})){
                            Text("Green").tag(ChromaKeySettings.KeyColor.green);Text("Blue").tag(ChromaKeySettings.KeyColor.blue)
                        }.labelsHidden().accessibilityLabel("Chroma key color").frame(maxWidth:100)
                    }
                    if store.selectedClip?.chromaKey != nil {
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
