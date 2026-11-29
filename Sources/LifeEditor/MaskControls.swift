import SwiftUI
import LifeCore

struct MaskControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    init(store:EditorStore,expanded:Bool=false){self.store=store;_expanded=State(initialValue:expanded)}
    var body:some View {
        if store.selectedAcceptsMask {
            DisclosureGroup("Mask",isExpanded:$expanded){
                VStack(spacing:8){
                    HStack {
                        Picker("Shape",selection:Binding(get:{store.selectedClip?.mask?.shape.rawValue ?? "none"},set:{value in
                            guard let shape=ClipMask.Shape(rawValue:value) else{store.setSelectedMask(nil);return}
                            var mask=store.selectedClip?.mask ?? ClipMask();mask.shape=shape;store.setSelectedMask(mask)
                        })){
                            Text("None").tag("none");Text("Rectangle").tag("rectangle");Text("Ellipse").tag("ellipse")
                        }.labelsHidden().accessibilityLabel("Mask shape")
                        Button{store.toggleMaskEditing()}label:{Image(systemName:"viewfinder").frame(width:24,height:24)}
                            .tint(store.editingMask ? .accentColor:.primary).help("Move and resize mask in viewer").accessibilityLabel("Edit mask in viewer").accessibilityValue(store.editingMask ? "On":"Off").disabled(store.selectedClip?.mask==nil)
                    }
                    if store.selectedClip?.mask != nil {
                        HStack{field("X",\.x);field("Y",\.y)}
                        HStack{field("W",\.width);field("H",\.height)}
                        HStack {
                            Text("Feather")
                            Slider(value:Binding(get:{store.selectedClip?.mask?.feather ?? 0},set:{value in update{$0.feather=value}}),in:0...0.5,onEditingChanged:{value in if value{store.beginGesture()}else{store.endGesture()}}).accessibilityLabel("Mask feather")
                            Text(String(format:"%.0f%%",(store.selectedClip?.mask?.feather ?? 0)*100)).font(.caption.monospacedDigit()).frame(width:30)
                        }
                        HStack {
                            Toggle("Invert",isOn:Binding(get:{store.selectedClip?.mask?.inverted ?? false},set:{value in update{$0.inverted=value}})).toggleStyle(.checkbox)
                            Spacer();Button("Reset"){store.setSelectedMask(.init())}
                        }
                    }
                }.padding(.top,8)
            }
        }
    }
    private func update(_ change:(inout ClipMask)->Void){guard var mask=store.selectedClip?.mask else{return};change(&mask);store.setSelectedMask(mask)}
    private func field(_ title:String,_ key:WritableKeyPath<ClipMask,Double>)->some View {
        HStack(spacing:4){Text(title).foregroundStyle(.secondary);TextField(title,value:Binding(get:{(store.selectedClip?.mask?[keyPath:key] ?? 0)*100},set:{value in update{$0[keyPath:key]=value/100}}),format:.number.precision(.fractionLength(2))).textFieldStyle(.roundedBorder).accessibilityLabel("Mask \(title) percent")}
    }
}
