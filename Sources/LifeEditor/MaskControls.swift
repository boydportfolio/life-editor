import SwiftUI
import LifeCore

struct MaskControls:View {
    @ObservedObject var store:EditorStore
    init(store:EditorStore,expanded:Bool=false){self.store=store}
    var body:some View {
        if store.selectedAcceptsMask {
            VStack(alignment:.leading,spacing:18){
                HStack(spacing:6){
                    ClipToolButton(title:"None",symbol:"square.dashed",selected:store.selectedClip?.mask==nil){store.setSelectedMask(nil)}
                    ClipToolButton(title:"Rectangle",symbol:"rectangle",selected:store.selectedClip?.mask?.shape == .rectangle){shape(.rectangle)}
                    ClipToolButton(title:"Ellipse",symbol:"circle",selected:store.selectedClip?.mask?.shape == .ellipse){shape(.ellipse)}
                }
                if store.selectedClip?.mask != nil {
                    EditorToggleCard(title:"Edit in viewer",symbol:"viewfinder",isOn:Binding(get:{store.editingMask},set:{_ in store.toggleMaskEditing()}))
                    control("Left",\.x,0...max(0,1-(store.selectedClip?.mask?.width ?? 0.5)))
                    control("Top",\.y,0...max(0,1-(store.selectedClip?.mask?.height ?? 0.5)))
                    control("Width",\.width,0.001...max(0.001,1-(store.selectedClip?.mask?.x ?? 0.25)))
                    control("Height",\.height,0.001...max(0.001,1-(store.selectedClip?.mask?.y ?? 0.25)))
                    control("Soft edge",\.feather,0...0.5)
                    EditorToggleCard(title:"Invert mask",symbol:"circle.lefthalf.filled",isOn:Binding(get:{store.selectedClip?.mask?.inverted ?? false},set:{value in update{$0.inverted=value}}))
                    Button("Reset mask"){store.setSelectedMask(.init())}.buttonStyle(.plain).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                }
            }
        }else{Text("Select a video, photo or graphic to mask.").foregroundStyle(.secondary)}
    }
    private func shape(_ shape:ClipMask.Shape){var mask=store.selectedClip?.mask ?? .init();mask.shape=shape;store.setSelectedMask(mask)}
    private func update(_ change:(inout ClipMask)->Void){guard var mask=store.selectedClip?.mask else{return};change(&mask);store.setSelectedMask(mask)}
    private func control(_ title:String,_ key:WritableKeyPath<ClipMask,Double>,_ range:ClosedRange<Double>)->some View {
        EditorNumericControl(title:title,value:Binding(get:{store.selectedClip?.mask?[keyPath:key] ?? 0},set:{value in update{$0[keyPath:key]=value}}),range:range,step:0.01,format:"%.3f",onEditingChanged:{if $0{store.beginGesture()}else{store.endGesture()}})
    }
}
