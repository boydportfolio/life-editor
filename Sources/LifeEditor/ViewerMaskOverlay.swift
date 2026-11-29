import SwiftUI
import LifeCore

enum MaskHandleGeometry {
    /// The opposite corner remains fixed; all geometry stays inside the canvas.
    static func changing(_ mask:ClipMask,dx:Double,dy:Double,corner:Int?)->ClipMask {
        guard dx.isFinite,dy.isFinite else{return mask}
        var result=mask
        if let corner {
            let left=corner%2==0,top=corner<2
            let x0=left ? max(0,min(mask.x+mask.width-0.001,mask.x+dx)):mask.x
            let y0=top ? max(0,min(mask.y+mask.height-0.001,mask.y+dy)):mask.y
            let x1=left ? mask.x+mask.width:max(mask.x+0.001,min(1,mask.x+mask.width+dx))
            let y1=top ? mask.y+mask.height:max(mask.y+0.001,min(1,mask.y+mask.height+dy))
            result.x=x0;result.y=y0;result.width=x1-x0;result.height=y1-y0
        }else{
            result.x=max(0,min(1-mask.width,mask.x+dx));result.y=max(0,min(1-mask.height,mask.y+dy))
        }
        return result.isValid ? result:mask
    }
    static func delta(from start:CGPoint,to end:CGPoint,visual:VisualTransform,canvas:CGSize,origin:CGPoint)->CGSize {
        guard canvas.width>0,canvas.height>0 else{return .zero}
        let inverse=DrawingPreviewGeometry.transform(visual,canvas:canvas,origin:origin).inverted()
        let a=start.applying(inverse),b=end.applying(inverse)
        return .init(width:(b.x-a.x)/canvas.width,height:(b.y-a.y)/canvas.height)
    }
}

/// Ghost handles change only local state while dragging. Release validates the
/// captured project, selection and clock before making one undoable edit.
struct ViewerMaskOverlay:View {
    @ObservedObject var store:EditorStore
    let canvas:CGSize
    let origin:CGPoint
    private struct Drag {
        let document:ProjectDocument
        let clipID:UUID
        let time:RationalTime
        let mask:ClipMask
        let visual:VisualTransform
        var candidate:ClipMask
    }
    @State private var drag:Drag?
    @State private var cancelled=false
    var body:some View {
        ZStack {
            if let clip=store.selectedClip,let original=clip.mask,store.selectedAcceptsMask,
               clip.start<=store.playheadTime,store.playheadTime<clip.end {
                let mask=drag?.candidate ?? original,visual=drag?.visual ?? store.selectedEvaluatedVisual
                let transform=DrawingPreviewGeometry.transform(visual,canvas:canvas,origin:origin)
                let rect=CGRect(x:mask.x*canvas.width,y:mask.y*canvas.height,width:mask.width*canvas.width,height:mask.height*canvas.height)
                let path=(mask.shape == .ellipse ? Path(ellipseIn:rect):Path(rect)).applying(transform)
                path.fill(.clear).contentShape(path).gesture(gesture(corner:nil))
                path.stroke(.yellow,style:.init(lineWidth:1.5,dash:[5,3])).allowsHitTesting(false)
                ForEach(0..<4,id:\.self){corner in
                    let point=CGPoint(x:corner%2==0 ? rect.minX:rect.maxX,y:corner<2 ? rect.minY:rect.maxY).applying(transform)
                    Rectangle().fill(.yellow).frame(width:10,height:10).contentShape(Rectangle().inset(by:-7)).position(point).gesture(gesture(corner:corner)).accessibilityHidden(true)
                }
                VStack{HStack{Spacer();Button{if drag != nil{cancelled=true};drag=nil;store.editingMask=false}label:{Image(systemName:"checkmark").frame(width:28,height:28)}.buttonStyle(.bordered).help("Finish mask editing · Esc").accessibilityLabel("Finish mask editing")};Spacer()}.padding(12)
            }
        }.coordinateSpace(name:"maskCanvas")
        .onExitCommand{if drag != nil{cancelled=true};drag=nil;store.editingMask=false}
        .onChange(of:store.document){_,_ in if drag != nil{cancelled=true};drag=nil}
        .onChange(of:store.selection){_,_ in if drag != nil{cancelled=true};drag=nil}
        .onChange(of:store.playheadTime){_,_ in if drag != nil{cancelled=true};drag=nil}
        .accessibilityElement(children:.contain).accessibilityLabel("Mask handles. Numeric mask position and size are available in Clip controls.")
    }
    private func gesture(corner:Int?)->some Gesture {
        DragGesture(coordinateSpace:.named("maskCanvas")).onChanged{value in
            guard !cancelled else{return}
            if drag==nil {
                guard let clip=store.selectedClip,let mask=clip.mask,
                      !store.document.sequence.tracks.contains(where:{$0.isLocked && $0.clips.contains{$0.id==clip.id}}) else{return}
                store.stopPlayback()
                drag=Drag(document:store.document,clipID:clip.id,time:store.playheadTime,mask:mask,visual:store.selectedEvaluatedVisual,candidate:mask)
            }
            guard var current=drag,current.document==store.document,current.clipID==store.selection,current.time==store.playheadTime else{cancelled=true;drag=nil;return}
            let delta=MaskHandleGeometry.delta(from:value.startLocation,to:value.location,visual:current.visual,canvas:canvas,origin:origin)
            current.candidate=MaskHandleGeometry.changing(current.mask,dx:delta.width,dy:delta.height,corner:corner);drag=current
        }.onEnded{_ in
            defer{cancelled=false}
            guard !cancelled,let current=drag else{return};drag=nil
            store.commitMask(current.candidate,clipID:current.clipID,baseline:current.document,time:current.time)
        }
    }
}
