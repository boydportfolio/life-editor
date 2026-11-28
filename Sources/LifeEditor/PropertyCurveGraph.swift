import SwiftUI
import AppKit
import LifeCore

struct PropertyCurveGeometry {
    let size:CGSize
    let duration:Double
    let values:ClosedRange<Double>
    var plot:CGRect{CGRect(x:48,y:14,width:max(1,size.width-64),height:max(1,size.height-44))}
    func position(time:Double,value:Double)->CGPoint {
        CGPoint(x:plot.minX+time/max(0.000001,duration)*plot.width,
                y:plot.maxY-(value-values.lowerBound)/max(0.000000001,values.upperBound-values.lowerBound)*plot.height)
    }
    func deltas(_ translation:CGSize)->(seconds:Double,value:Double) {
        (translation.width/plot.width*duration,-translation.height/plot.height*(values.upperBound-values.lowerBound))
    }
    static func visibleDomain(curve:PropertyAnimation,clip:Clip)->ClosedRange<Double> {
        let supported=curve.range(in:clip) ?? 0...1
        var values=[curve.value(at:.zero),curve.value(at:clip.duration)]
        values += curve.points.compactMap{point in
            guard let local=try? curve.localTime(for:point),local >= .zero,local<=clip.duration else{return nil}
            return point.value
        }
        let low=values.min() ?? supported.lowerBound,high=values.max() ?? supported.upperBound
        let padding=max((high-low)*0.1,max(abs(low)*0.1,(supported.upperBound-supported.lowerBound)*0.005))
        let lower=max(supported.lowerBound,low-padding),upper=min(supported.upperBound,high+padding)
        return upper>lower ? lower...upper:supported
    }
    static func clock(_ seconds:Double)throws->RationalTime {
        guard seconds.isFinite,abs(seconds)<=86400 else{throw PropertyGraphError.bounds}
        return .init(value:Int64((seconds*48000).rounded()),timescale:48000)
    }
}

/// A compact inspector popover. Ghost curves are local view state; the saved
/// graph is replaced once on release and can always be cancelled before commit.
struct PropertyCurveGraph:View {
    @ObservedObject var store:EditorStore
    @Environment(\.dismiss) private var dismiss
    let target:PropertyAnimation
    @Binding var selectedIDs:Set<UUID>
    @State private var ignoredPress=false
    @State private var gesture:GraphGesture?
    @State private var proposal:PropertyGraphProposal?
    @State private var feedback:String?
    @State private var shiftTime="0"
    @State private var shiftValue="0"
    @FocusState private var focused:Bool
    private struct GraphGesture {
        let baseline:ProjectDocument
        let clip:Clip
        let curve:PropertyAnimation
        let ids:Set<UUID>
        let domain:ClosedRange<Double>
    }
    private var clip:Clip?{store.selectedClip}
    private var curve:PropertyAnimation?{clip?.propertyAnimations?.first{$0.identity==target.identity}}
    private var displayedCurve:PropertyAnimation? {
        proposal?.document.sequence.tracks.flatMap(\.clips).first{$0.id==store.selection}?.propertyAnimations?.first{$0.identity==target.identity} ?? curve
    }
    private var editable:Bool{store.canEditPropertyKeys && store.supportsPropertyAnimation(target) && !(store.playing && store.switchArmed)}
    private var visible:[(point:AutomationPoint,local:RationalTime)]{store.visiblePropertyKeys(target)}
    var body:some View {
        VStack(spacing:10){
            HStack{
                Text("Property curve").font(.headline)
                Spacer()
                Button{selectedIDs=Set(visible.map(\.point.id))}label:{Image(systemName:"checkmark.circle").frame(width:26,height:28)}.help("Select visible keys").accessibilityLabel("Select visible graph keys")
                Button{selectedIDs=[]}label:{Image(systemName:"circle").frame(width:26,height:28)}.help("Clear selection").accessibilityLabel("Clear graph key selection")
                Button{store.copyPropertyKeys(target,ids:selectedIDs)}label:{Image(systemName:"doc.on.doc").frame(width:26,height:28)}.help("Copy selected keys").accessibilityLabel("Copy graph keys").disabled(selectedIDs.isEmpty)
                Button{store.pastePropertyKeys(target)}label:{Image(systemName:"doc.on.clipboard").frame(width:26,height:28)}.help("Paste at playhead").accessibilityLabel("Paste graph keys").disabled(!editable || store.selectedPropertyLocalTime==nil)
                Button{store.removePropertyKeys(target,ids:selectedIDs);selectedIDs=[]}label:{Image(systemName:"trash").frame(width:26,height:28)}.help("Delete selected keys").accessibilityLabel("Delete graph keys").disabled(!editable || selectedIDs.isEmpty)
            }.buttonStyle(.plain)
            if let clip,let shown=displayedCurve {
                GeometryReader{geometry in
                    let domain=gesture?.domain ?? PropertyCurveGeometry.visibleDomain(curve:shown,clip:clip)
                    let coordinates=PropertyCurveGeometry(size:geometry.size,duration:clip.duration.seconds,values:domain)
                    Canvas{context,size in draw(context:&context,coordinates:coordinates,curve:shown,clip:clip)}
                        .background(.black.opacity(0.3),in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:0).onChanged{value in drag(value,coordinates:coordinates)}.onEnded{_ in finish()})
                        .accessibilityLabel("Property keyframe graph")
                        .accessibilityValue("\(visible.count) visible keys; \(selectedIDs.count) selected")
                        .accessibilityHint("Use the key chooser and shift fields for keyboard editing.")
                }.frame(height:220)
            }else{
                Image(systemName:"waveform.path").font(.title).foregroundStyle(.secondary).frame(height:220)
            }
            HStack(spacing:8){
                Text("Shift time").font(.caption)
                TextField("Seconds",text:$shiftTime).frame(width:72).textFieldStyle(.roundedBorder).accessibilityLabel("Shift selected key times in seconds")
                Text("s").font(.caption).foregroundStyle(.secondary)
                Text("Value").font(.caption)
                TextField("Value delta",text:$shiftValue).frame(width:72).textFieldStyle(.roundedBorder).accessibilityLabel("Shift selected key values")
                Button("Apply",action:applyNumeric).disabled(!editable || selectedIDs.isEmpty || gesture != nil)
                Spacer()
                Menu("Interpolation"){
                    ForEach([Interpolation.linear,.eased,.hold],id:\.rawValue){mode in
                        Button(mode.rawValue.capitalized){setInterpolation(mode)}
                    }
                }.fixedSize().disabled(!editable || selectedIDs.isEmpty)
            }
            HStack{
                Text(feedback ?? "\(selectedIDs.count) selected · Shift-click to select more").font(.caption).foregroundStyle(feedback==nil ? Color.secondary:Color.orange).lineLimit(2)
                Spacer()
                if gesture != nil{Button("Cancel"){cancel()}.keyboardShortcut(.cancelAction)}
            }.frame(minHeight:22)
        }.padding(14).frame(width:520)
            .focusable().focused($focused).onAppear{focused=true;ignoredPress=false}
            .onExitCommand{if gesture != nil || ignoredPress{cancel()}else{dismiss()}}
            .onChange(of:store.selection){_,_ in cancel();selectedIDs=[]}
            .onChange(of:target.identity){_,_ in cancel();selectedIDs=[]}
            .onChange(of:store.document){_,_ in
                if gesture != nil{cancel();feedback=PropertyGraphError.stale.localizedDescription}
                selectedIDs.formIntersection(Set(visible.map(\.point.id)))
            }
            .onDisappear{cancel()}
    }
    private func draw(context:inout GraphicsContext,coordinates:PropertyCurveGeometry,curve:PropertyAnimation,clip:Clip){
        let plot=coordinates.plot
        for division in 0...4 {
            let x=plot.minX+Double(division)/4*plot.width,y=plot.minY+Double(division)/4*plot.height
            var grid=Path();grid.move(to:.init(x:x,y:plot.minY));grid.addLine(to:.init(x:x,y:plot.maxY));grid.move(to:.init(x:plot.minX,y:y));grid.addLine(to:.init(x:plot.maxX,y:y))
            context.stroke(grid,with:.color(.white.opacity(0.09)),lineWidth:1)
            let seconds=Double(division)/4*clip.duration.seconds
            context.draw(Text(String(format:"%.2f",seconds)).font(.system(size:9,design:.monospaced)).foregroundColor(.secondary),at:.init(x:x,y:plot.maxY+14))
        }
        context.draw(Text(String(format:"%.3g",coordinates.values.upperBound)).font(.system(size:9,design:.monospaced)).foregroundColor(.secondary),at:.init(x:plot.minX-6,y:plot.minY),anchor:.trailing)
        context.draw(Text(String(format:"%.3g",coordinates.values.lowerBound)).font(.system(size:9,design:.monospaced)).foregroundColor(.secondary),at:.init(x:plot.minX-6,y:plot.maxY),anchor:.trailing)
        var times=(0...192).map{clip.duration.seconds*Double($0)/192}
        for point in curve.points {
            guard let local=try? curve.localTime(for:point),local >= .zero,local<=clip.duration else{continue}
            times.append(local.seconds)
            if local > .zero{times.append(max(0,local.seconds-max(1/48000,clip.duration.seconds/100000)))}
        }
        times.sort()
        var path=Path()
        for (index,time) in times.enumerated(){
            guard let stamp=try? PropertyCurveGeometry.clock(time) else{continue}
            let point=coordinates.position(time:time,value:curve.value(at:stamp))
            if index==0{path.move(to:point)}else{path.addLine(to:point)}
        }
        context.stroke(path,with:.color(feedback==nil ? .accentColor:.orange),lineWidth:2)
        for point in curve.points {
            guard let local=try? curve.localTime(for:point),local >= .zero,local<=clip.duration else{continue}
            let center=coordinates.position(time:local.seconds,value:point.value)
            let box=CGRect(x:center.x-5,y:center.y-5,width:10,height:10)
            context.fill(Path(ellipseIn:box),with:.color(selectedIDs.contains(point.id) ? .white:.accentColor))
        }
        let local=store.playheadTime.seconds-clip.start.seconds
        if (0...clip.duration.seconds).contains(local){
            let x=coordinates.position(time:local,value:0).x
            var playhead=Path();playhead.move(to:.init(x:x,y:plot.minY));playhead.addLine(to:.init(x:x,y:plot.maxY))
            context.stroke(playhead,with:.color(.white.opacity(0.4)),style:StrokeStyle(lineWidth:1,dash:[3,3]))
        }
    }
    private func drag(_ value:DragGesture.Value,coordinates:PropertyCurveGeometry){
        guard !ignoredPress,editable,let clip,let curve else{return}
        if gesture==nil {
            let hits=visible.map{entry in (entry.point.id,coordinates.position(time:entry.local.seconds,value:entry.point.value))}
            guard let nearest=hits.min(by:{hypot($0.1.x-value.startLocation.x,$0.1.y-value.startLocation.y)<hypot($1.1.x-value.startLocation.x,$1.1.y-value.startLocation.y)}),hypot(nearest.1.x-value.startLocation.x,nearest.1.y-value.startLocation.y)<=13 else{return}
            if NSEvent.modifierFlags.contains(.shift){
                if selectedIDs.contains(nearest.0){selectedIDs.remove(nearest.0)}else{selectedIDs.insert(nearest.0)}
            }else if !selectedIDs.contains(nearest.0){selectedIDs=[nearest.0]}
            guard selectedIDs.contains(nearest.0) else{ignoredPress=true;return}
            gesture=GraphGesture(baseline:store.document,clip:clip,curve:curve,ids:selectedIDs,domain:coordinates.values)
            feedback=nil
        }
        guard let gesture else{return}
        let coordinates=PropertyCurveGeometry(size:coordinates.size,duration:gesture.clip.duration.seconds,values:gesture.domain)
        let delta=coordinates.deltas(value.translation)
        do{
            proposal=try store.proposePropertyGraphEdit(target,ids:gesture.ids,timeDelta:PropertyCurveGeometry.clock(delta.seconds),valueDelta:delta.value,baseline:gesture.baseline)
            feedback=nil
        }catch{proposal=nil;feedback=error.localizedDescription}
    }
    private func finish(){
        if let proposal{_ = store.commitPropertyGraphEdit(proposal)}
        gesture=nil;proposal=nil;ignoredPress=false
    }
    private func cancel(){ignoredPress = gesture != nil || ignoredPress;gesture=nil;proposal=nil;feedback=nil}
    private func applyNumeric(){
        guard let seconds=Double(shiftTime),let delta=Double(shiftValue) else{feedback=PropertyGraphError.bounds.localizedDescription;return}
        do{
            let proposed=try store.proposePropertyGraphEdit(target,ids:selectedIDs,timeDelta:PropertyCurveGeometry.clock(seconds),valueDelta:delta)
            if store.commitPropertyGraphEdit(proposed){feedback=nil}
        }catch{feedback=error.localizedDescription}
    }
    private func setInterpolation(_ mode:Interpolation){
        guard editable else{return}
        store.beginGesture()
        for id in selectedIDs{store.setPropertyInterpolation(target,pointID:id,curve:mode)}
        store.endGesture()
    }
}
