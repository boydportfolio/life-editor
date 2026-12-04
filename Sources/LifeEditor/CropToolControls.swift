import SwiftUI
import LifeCore

struct CropToolControls:View {
    @ObservedObject var store:EditorStore
    @State private var source:CropSize?
    @State private var failure:String?
    private var visual:VisualTransform{store.selectedEvaluatedVisual}
    private var canvas:CropSize{.init(width:Double(store.document.sequence.settings.width),height:Double(store.document.sequence.settings.height))}
    private var identity:String{(store.selection?.uuidString ?? "")+(store.document.assets.first{$0.id==store.selectedClip?.assetID}?.url.absoluteString ?? "")}
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())],spacing:8){
                ForEach(CropAspect.allCases,id:\.self){aspect in
                    Button{apply(aspect)}label:{VStack(spacing:7){Image(systemName:aspect == .portrait ? "rectangle.portrait":"crop");Text(aspect.rawValue).font(.caption.weight(.semibold))}.frame(maxWidth:.infinity).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain).disabled(source==nil)
                }
            }
            HStack{ClipToolButton(title:"Fit",symbol:"arrow.down.right.and.arrow.up.left"){place(.fit)};ClipToolButton(title:"Fill",symbol:"arrow.up.left.and.arrow.down.right"){place(.fill)}}.disabled(source==nil)
            edge("Left",\.cropLeft,opposite:visual.cropRight)
            edge("Right",\.cropRight,opposite:visual.cropLeft)
            edge("Top",\.cropTop,opposite:visual.cropBottom)
            edge("Bottom",\.cropBottom,opposite:visual.cropTop)
            EditorNumericControl(title:"Straighten",value:Binding(get:{visual.rotationDegrees},set:{number in change{$0.rotationDegrees=number}}),range:-36000...36000,step:0.1,format:"%.2f",onEditingChanged:gesture)
            Button{store.setSelectedVisualTransform(CropGeometry.resettingCrop(in:visual))}label:{Label("Reset crop",systemImage:"arrow.counterclockwise").frame(maxWidth:.infinity).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            if let failure{Text(failure).font(.caption).foregroundStyle(.orange)}
        }.task(id:identity){await dimensions()}
    }
    private func edge(_ title:String,_ key:WritableKeyPath<VisualTransform,Double>,opposite:Double)->some View {
        EditorNumericControl(title:title,value:Binding(get:{visual[keyPath:key]},set:{number in change{$0[keyPath:key]=number}}),range:0...max(0,0.999-opposite),step:0.01,format:"%.3f",onEditingChanged:gesture)
    }
    private func change(_ update:(inout VisualTransform)->Void){var next=visual;update(&next);store.setSelectedVisualTransform(next)}
    private func gesture(_ active:Bool){if active{store.beginGesture()}else{store.endGesture()}}
    private func apply(_ aspect:CropAspect){
        guard let source else{return}
        do{store.setSelectedVisualTransform(try CropGeometry.applying(aspect,to:visual,source:source))}catch{store.error=error.localizedDescription}
    }
    private func place(_ mode:CropFitMode){
        guard let source else{return}
        do{store.setSelectedVisualTransform(try CropGeometry.placing(visual,source:source,canvas:canvas,mode:mode))}catch{store.error=error.localizedDescription}
    }
    private func dimensions()async {
        source=nil;failure=nil
        let asset=store.document.assets.first{$0.id==store.selectedClip?.assetID}
        do{let size=try await VisualControls.sourceDimensions(asset:asset,canvas:canvas);try Task.checkCancellation();source=size}
        catch{if !Task.isCancelled{failure=error.localizedDescription}}
    }
}
