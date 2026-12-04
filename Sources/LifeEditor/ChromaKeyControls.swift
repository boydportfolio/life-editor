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
    init(store:EditorStore,expanded:Bool=false){self.store=store}
    var body:some View {
        if store.selectedAcceptsMask,let clipID=store.selection {
            VStack(alignment:.leading,spacing:18){
                EditorToggleCard(title:"Remove key color",symbol:"person.crop.rectangle",isOn:Binding(get:{store.selectedClip?.chromaKey?.isEnabled ?? false},set:{value in update{$0.isEnabled=value}}))
                HStack(spacing:6){
                    color("Green",.green,"circle.fill")
                    color("Blue",.blue,"circle.fill")
                    color("Custom",.custom,"eyedropper")
                }
                if store.selectedClip?.chromaKey != nil {
                    if store.selectedClip?.chromaKey?.color == .custom {
                        SharedColorPicker(label:"Key sample",color:Binding(get:{store.selectedClip?.chromaKey?.customColor ?? .init(red:0,green:1,blue:0)},set:{store.setSelectedCustomKeyColor($0,clipID:clipID)}),store:store)
                    }
                    slider("Tolerance",\.tolerance)
                    slider("Soft edge",\.softness)
                    slider("Remove color spill",\.spill)
                    HStack{Button("Reset"){store.setSelectedChromaKey(.init())};Spacer();Button("Remove key"){store.setSelectedChromaKey(nil)}}.buttonStyle(.plain).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                }
            }
        }else{Text("Select a visual clip to remove a background color.").foregroundStyle(.secondary)}
    }
    private func color(_ title:String,_ color:ChromaKeySettings.KeyColor,_ symbol:String)->some View {
        ClipToolButton(title:title,symbol:symbol,selected:store.selectedClip?.chromaKey?.color == color){update{settings in settings.color=color;settings.isEnabled=true;if color == .custom,settings.customColor==nil{settings.customColor = .init(red:0,green:1,blue:0)}}}
    }
    private func update(_ change:(inout ChromaKeySettings)->Void){var settings=store.selectedClip?.chromaKey ?? .init();change(&settings);store.setSelectedChromaKey(settings)}
    private func slider(_ title:String,_ key:WritableKeyPath<ChromaKeySettings,Double>)->some View {
        EditorNumericControl(title:title,value:Binding(get:{store.selectedClip?.chromaKey?[keyPath:key] ?? 0},set:{value in update{$0[keyPath:key]=value}}),range:0...1,step:0.01,format:"%.3f",onEditingChanged:{if $0{store.beginGesture()}else{store.endGesture()}})
    }
}
