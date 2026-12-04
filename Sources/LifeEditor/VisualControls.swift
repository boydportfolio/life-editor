import SwiftUI
@preconcurrency import AVFoundation
import CoreImage
import LifeCore

struct VisualControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    @State private var source:CropSize?
    @State private var dimensionsError:String?
    @State private var aspect:CropAspect = .free
    @State private var straightenBase:Double=0
    @State private var straightenAngle:Double=0
    private var visual:VisualTransform{store.selectedEvaluatedVisual}
    private var canvas:CropSize{.init(width:Double(store.document.sequence.settings.width),height:Double(store.document.sequence.settings.height))}
    private var sourceKey:String {
        let asset=store.document.assets.first{$0.id==store.selectedClip?.assetID}
        return "\(store.selection?.uuidString ?? "")|\(asset?.preparedURL?.absoluteString ?? asset?.url.absoluteString ?? "canvas")|\(canvas.width)x\(canvas.height)"
    }
    var body:some View {
        VStack(spacing:8){
            VisualAnimationControls(store:store)
            MaskControls(store:store)
            ChromaKeyControls(store:store)
            HStack{
                Picker("Crop",selection:Binding(get:{aspect},set:{value in setAspect(value)})){
                    ForEach(CropAspect.allCases,id:\.self){Text($0.rawValue).tag($0)}
                }.help("Apply a source crop ratio; Free leaves edges independent").disabled(source==nil)
                Button{aspect = .free;store.setSelectedVisualTransform(CropGeometry.resettingCrop(in:visual))}label:{Image(systemName:"arrow.counterclockwise").frame(width:24,height:24)}.help("Reset crop").accessibilityLabel("Reset crop")
                if let dimensionsError{Image(systemName:"exclamationmark.triangle").foregroundStyle(.orange).help(dimensionsError).accessibilityLabel(dimensionsError)}
            }
            HStack{
                Button{place(.fit)}label:{Label("Fit",systemImage:"arrow.down.right.and.arrow.up.left")}.help("Fit the rotated crop inside the canvas").accessibilityLabel("Fit cropped image")
                Button{place(.fill)}label:{Label("Fill",systemImage:"arrow.up.left.and.arrow.down.right")}.help("Fill the canvas with the rotated crop").accessibilityLabel("Fill canvas")
                Spacer()
            }.disabled(source==nil)
            HStack{
                Text("Straighten")
                Slider(value:Binding(get:{straightenAngle},set:{angle in straightenAngle=angle;{var v=visual;v.rotationDegrees=straightenBase+angle;store.setSelectedVisualTransform(v)}()}),in:-45...45,onEditingChanged:{editing in if editing{store.beginGesture()}else{store.endGesture()}}).accessibilityLabel("Straighten angle")
                Text(String(format:"%+.1f°",straightenAngle)).font(.caption.monospacedDigit()).frame(width:46)
            }
            DisclosureGroup("Transform",isExpanded:$expanded){
                VStack(spacing:8){
                    HStack{field("X",\.x);field("Y",\.y)}
                    HStack{field("Scale X",\.scaleX);field("Y",\.scaleY)}
                    field("Rotate",\.rotationDegrees)
                    HStack{
                        Button{store.editSelected{clip in var v=clip.visual ?? .init();v.flipHorizontal.toggle();clip.visual=v}}label:{Image(systemName:"arrow.left.and.right").frame(width:24,height:24)}.help("Flip horizontal").accessibilityLabel("Flip horizontal")
                        Button{store.editSelected{clip in var v=clip.visual ?? .init();v.flipVertical.toggle();clip.visual=v}}label:{Image(systemName:"arrow.up.and.down").frame(width:24,height:24)}.help("Flip vertical").accessibilityLabel("Flip vertical")
                        Spacer();Button("Reset"){aspect = .free;store.editSelected{$0.visual=nil;$0.visualAnimation=nil}}
                    }
                    HStack{field("Crop L",\.cropLeft);field("R",\.cropRight)}
                    HStack{field("Crop T",\.cropTop);field("B",\.cropBottom)}
                }.padding(.top,8)
            }
        }
        .task(id:sourceKey){await loadDimensions()}
        .onAppear{syncStraighten(visual.rotationDegrees)}
        .onChange(of:store.selection){_,_ in aspect = .free;syncStraighten(visual.rotationDegrees)}
        .onChange(of:visual.rotationDegrees){_,value in
            if abs(value-straightenBase-straightenAngle)>0.000001{syncStraighten(value)}
        }
        .onChange(of:store.selectedClip?.visual){_,value in
            guard let source,let ratio=aspect.ratio else{return}
            let v=value ?? .init(),actual=source.width*(1-v.cropLeft-v.cropRight)/(source.height*(1-v.cropTop-v.cropBottom))
            if abs(actual-ratio)>0.0001{aspect = .free}
        }
    }
    private func syncStraighten(_ rotation:Double){let parts=CropGeometry.straightenComponents(rotation);straightenBase=parts.base;straightenAngle=parts.angle}
    private func setAspect(_ value:CropAspect){
        aspect=value
        guard let source,value != .free else{return}
        do{let updated=try CropGeometry.applying(value,to:visual,source:source);store.setSelectedVisualTransform(updated)}
        catch{store.error=error.localizedDescription}
    }
    private func place(_ mode:CropFitMode){
        guard let source else{return}
        do{let updated=try CropGeometry.placing(visual,source:source,canvas:canvas,mode:mode);store.setSelectedVisualTransform(updated)}
        catch{store.error=error.localizedDescription}
    }
    private func loadDimensions()async {
        source=nil;dimensionsError=nil
        guard let clip=store.selectedClip else{return}
        let asset=(clip.title != nil || clip.graphic != nil) ? nil:store.document.assets.first{$0.id==clip.assetID}
        if clip.title == nil,clip.graphic == nil,asset == nil{dimensionsError="Missing media";return}
        let canvas=canvas
        let task=Task.detached(priority:.userInitiated){try await Self.sourceDimensions(asset:asset,canvas:canvas)}
        do{let size=try await withTaskCancellationHandler{try await task.value}onCancel:{task.cancel()};try Task.checkCancellation();source=size}
        catch{if !Task.isCancelled{dimensionsError=error.localizedDescription}}
    }
    nonisolated static func sourceDimensions(asset:MediaAsset?,canvas:CropSize)async throws->CropSize {
        try Task.checkCancellation()
        guard let asset else{guard canvas.isValid else{throw CropGeometryError.dimensions};return canvas}
        let url=asset.preparedURL ?? asset.url
        let size:CropSize
        if asset.kind == .image {
            guard let image=CIImage(contentsOf:url,options:[.applyOrientationProperty:true]) else{throw CropGeometryError.dimensions}
            size = .init(width:image.extent.width,height:image.extent.height)
        }else{
            let avAsset=AVURLAsset(url:url)
            defer{withExtendedLifetime(avAsset){}}
            guard let track=try await avAsset.loadTracks(withMediaType:.video).first else{throw CropGeometryError.dimensions}
            let natural=try await track.load(.naturalSize),transform=try await track.load(.preferredTransform)
            let extent=CGRect(origin:.zero,size:natural).applying(transform)
            size = .init(width:abs(extent.width),height:abs(extent.height))
        }
        try Task.checkCancellation();guard size.isValid else{throw CropGeometryError.dimensions};return size
    }
    func field(_ label:String,_ key:WritableKeyPath<VisualTransform,Double>)->some View {
        HStack{Text(label);TextField(label,value:Binding(get:{visual[keyPath:key]},set:{value in
            var updated=visual;updated[keyPath:key]=value;store.setSelectedVisualTransform(updated)
        }),format:.number.precision(.fractionLength(2))).textFieldStyle(.roundedBorder).accessibilityLabel(label)}
    }
}
struct TitleControls:View {
    @ObservedObject var store:EditorStore
    var body:some View {
        VStack(spacing:10){
            if store.selectedCaptionTrack != nil{CaptionStyleControls(store:store)}
            TitleLayoutPresetControls(store:store)
            TextPresetControls(store:store)
            TitleFontControls(store:store)
            CaptionWordTimingControls(store:store)
            Text("Text entrance").font(.caption.weight(.semibold)).frame(maxWidth:.infinity,alignment:.leading)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6){
                Button{store.editSelected{$0.title?.animation=nil}}label:{Text("None").frame(maxWidth:.infinity).padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
                ForEach(TitleAnimationKind.allCases,id:\.self){kind in
                    Button{store.editSelected{clip in var animation=clip.title?.animation ?? TitleAnimation(kind:kind);animation.kind=kind;clip.title?.animation=animation}}label:{Text(kind.rawValue.capitalized).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(10).background(store.selectedClip?.title?.animation?.kind == kind ? Color.accentColor.opacity(0.2):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
                }
            }
            if store.selectedClip?.title?.animation != nil{
                EditorNumericControl(title:"Entrance seconds",value:Binding(get:{store.selectedClip?.title?.animation?.duration ?? 0.5},set:{value in store.editSelected{$0.title?.animation?.duration=value}}),range:0.05...10,step:0.05,format:"%.3f")
                if store.selectedClip?.title?.animation?.kind == .slide{
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:6){ForEach(Array(["arrow.left","arrow.right","arrow.up","arrow.down"].enumerated()),id:\.offset){index,symbol in
                        ClipToolButton(title:["Left","Right","Up","Down"][index],symbol:symbol,selected:store.selectedClip?.title?.animation?.direction == index){store.editSelected{$0.title?.animation?.direction=index}}
                    }}
                }
            }
            HStack{color("Text",\.color);color("Background",\.background)}
            TitleTypographyControls(store:store)
            TitleBackgroundControls(store:store)
            HStack{Text("Outline");Slider(value:Binding(get:{store.selectedClip?.title?.style?.outlineWidth ?? 0},set:{v in update{$0.outlineWidth=v}}),in:0...10).accessibilityLabel("Text outline width")}
        }
    }
    private func update(_ change:(inout TitleStyle)->Void){store.editSelected{clip in var style=clip.title?.style ?? TitleStyle();change(&style);clip.title?.style=style}}
    private func color(_ label:String,_ key:WritableKeyPath<TitleStyle,RGBAColor>)->some View{
        SharedColorPicker(label:label,color:Binding(get:{(store.selectedClip?.title?.style ?? .init())[keyPath:key]},set:{value in update{$0[keyPath:key]=value}}),store:store)
    }
}
