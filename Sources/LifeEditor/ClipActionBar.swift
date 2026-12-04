import SwiftUI
import LifeCore
import LifeMedia

/// The selected clip's tools live next to the timeline, where editing starts.
struct ClipActionBar:View {
    @ObservedObject var store:EditorStore
    let selected:ClipTool?
    let choose:(ClipTool)->Void
    private var locked:Bool{store.document.sequence.tracks.contains{$0.isLocked && $0.clips.contains{$0.id==store.selection}}}
    private var canEdit:Bool{store.selectedClip != nil && !locked && store.placementProposal == nil && !store.busy}
    @State private var search=""
    @State private var scrollIndex=0
    private var tools:[ClipTool]{ClipTool.allCases.filter{$0.matches(search)}}
    var body:some View {
        HStack(spacing:8){
            HStack(spacing:6){
                        ClipToolButton(title:"Split",symbol:"scissors"){store.split()}
                            .disabled(!canEdit || !playheadInsideClip)
                        ClipToolButton(title:"Duplicate",symbol:"plus.square.on.square"){
                            if let clip=store.selectedClip{store.apply(.duplicate(clipID:clip.id,to:clip.end))}
                        }.disabled(!canEdit)
                        ClipToolButton(title:"Delete",symbol:"trash"){store.deleteSelection()}.disabled(!canEdit)
            }
            Rectangle().fill(.white.opacity(0.12)).frame(width:1,height:34)
            Button{step(-1)}label:{Image(systemName:"chevron.left").frame(width:26,height:53)}
                .buttonStyle(.plain).accessibilityLabel("Previous editing tools").disabled(scrollIndex==0)
            ScrollViewReader{proxy in
                ScrollView(.horizontal,showsIndicators:true){
                    HStack(spacing:6){
                        ForEach(tools,id:\.self){tool in
                            ClipToolButton(title:tool.rawValue,symbol:tool.symbol,selected:selected==tool){choose(tool)}
                                .disabled(!tool.isAvailable(in:store)).id(tool)
                        }
                        if tools.isEmpty{Text("No matching tools").font(.caption).foregroundStyle(.secondary).padding(12)}
                    }.padding(.vertical,8)
                }
                .onChange(of:scrollIndex){_,index in
                    if tools.indices.contains(index){proxy.scrollTo(tools[index],anchor:.leading)}
                }
                .onChange(of:selected){_,tool in if let tool,tools.contains(tool){proxy.scrollTo(tool,anchor:.center)}}
                .onChange(of:search){_,_ in scrollIndex=0;if let first=tools.first{proxy.scrollTo(first,anchor:.leading)}}
            }
            Button{step(1)}label:{Image(systemName:"chevron.right").frame(width:26,height:53)}
                .buttonStyle(.plain).accessibilityLabel("Next editing tools").disabled(scrollIndex>=max(0,tools.count-1))
            HStack(spacing:6){
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("Find tool",text:$search).textFieldStyle(.plain).accessibilityLabel("Find editing tool")
                if !search.isEmpty{Button{search=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel("Clear tool search")}
            }.padding(9).frame(width:130).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:10))
        }.padding(.horizontal,8).background(Color.white.opacity(0.025))
    }
    private func step(_ direction:Int){scrollIndex=max(0,min(max(0,tools.count-1),scrollIndex+direction*5))}
    private var playheadInsideClip:Bool{guard let clip=store.selectedClip else{return false};return store.playhead>clip.start.seconds && store.playhead<clip.end.seconds}
}

struct ClipToolButton:View {
    let title:String
    let symbol:String
    var selected=false
    let action:()->Void
    @Environment(\.isEnabled) private var enabled
    var body:some View {
        Button(action:action){
            VStack(spacing:5){
                Image(systemName:symbol).font(.system(size:19,weight:.medium)).frame(height:22)
                Text(title).font(.system(size:10,weight:.semibold))
            }.frame(width:62,height:53)
                .foregroundStyle(selected ? Color(red:0.67,green:0.91,blue:0.85):Color.white.opacity(0.87))
                .background(selected ? Color(red:0.22,green:0.37,blue:0.34):Color.white.opacity(0.045),in:RoundedRectangle(cornerRadius:12))
                .overlay{RoundedRectangle(cornerRadius:12).stroke(selected ? Color(red:0.54,green:0.72,blue:0.69):.clear,lineWidth:1)}
                .opacity(enabled ? 1:0.35)
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected:[])
    }
}

struct ClipAdjustmentControls:View {
    @ObservedObject var store:EditorStore
    @State private var advanced=false
    var body:some View {
        VStack(alignment:.leading,spacing:22){
            Text("Make it look right").font(.title3.weight(.semibold))
            ForEach(NativeEffectRegistry.adjustments){definition in
                if let parameter=definition.parameters.first {
                    EditorNumericControl(title:definition.name,value:Binding(get:{value(definition.stableID,parameter)},set:{set(definition.stableID,$0)}),range:parameter.range,onEditingChanged:{active in if active{store.beginGesture()}else{store.endGesture()}})

                }
            }
            Button{store.resetAdjustments()}label:{Label("Reset adjustments",systemImage:"arrow.counterclockwise").frame(maxWidth:.infinity).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            Button{advanced.toggle()}label:{HStack{Text("Color tools");Spacer();Image(systemName:advanced ? "minus":"plus")}.padding(12).background(.white.opacity(0.05),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            if advanced {
                HStack{
                    Button{store.beginWhiteBalanceSampling()}label:{Label("Pick white balance",systemImage:"eyedropper")}.buttonStyle(.plain)
                    Spacer()
                    Button{store.resetWhiteBalance()}label:{Image(systemName:"arrow.counterclockwise")}.buttonStyle(.plain).accessibilityLabel("Reset white balance")
                }
                AdvancedColorControls(store:store)
            }
        }.padding(.vertical,4)
    }
    private func value(_ id:String,_ parameter:EffectParameterDefinition)->Double{store.selectedClip?.effects?.first{$0.stableID==id}?.parameters[parameter.name] ?? parameter.defaultValue}
    private func set(_ id:String,_ number:Double){
        store.editSelected{clip in
            var effects=clip.effects ?? []
            if let index=effects.firstIndex(where:{$0.stableID==id}){effects[index].parameters["value"]=number}
            else{var effect=NativeEffectRegistry.make(id);effect.parameters["value"]=number;effects.append(effect)}
            clip.effects=effects
        }
    }
}

struct ClipTransformControls:View {
    @ObservedObject var store:EditorStore
    @State private var uniformSize=true
    private var visual:VisualTransform{store.selectedEvaluatedVisual}
    private var available:Bool{store.document.sequence.tracks.first{$0.clips.contains{$0.id==store.selection}}?.kind != .audio && !store.selectedIsAdjustment}
    var body:some View {
        if available {
            VStack(alignment:.leading,spacing:22){
                Text("Frame your shot").font(.title3.weight(.semibold))
                HStack(spacing:8){
                    ClipToolButton(title:"Flip",symbol:"arrow.left.and.right",selected:visual.flipHorizontal){change{$0.flipHorizontal.toggle()}}
                    ClipToolButton(title:"Flip up",symbol:"arrow.up.and.down",selected:visual.flipVertical){change{$0.flipVertical.toggle()}}
                    ClipToolButton(title:"Rotate",symbol:"rotate.right"){change{$0.rotationDegrees+=90}}
                }
                EditorToggleCard(title:"Keep proportions",symbol:"link",isOn:$uniformSize)
                control("Width",value:visual.scaleX,range:0.001...100,format:"%.3f"){number in change{$0.scaleX=number;if uniformSize{$0.scaleY=number}}}
                if !uniformSize{control("Height",value:visual.scaleY,range:0.001...100,format:"%.3f"){number in change{$0.scaleY=number}}}
                control("Move left / right",value:visual.x,range:-10...10,format:"%.3f"){number in change{$0.x=number}}
                control("Move up / down",value:visual.y,range:-10...10,format:"%.3f"){number in change{$0.y=number}}
                control("Rotation",value:visual.rotationDegrees,range:-36000...36000,format:"%.2f"){number in change{$0.rotationDegrees=number}}
                Button{store.setSelectedVisualTransform(.init())}label:{Label("Reset framing",systemImage:"arrow.counterclockwise").frame(maxWidth:.infinity).padding(13).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            }
        }else{Text("Choose a visual clip to frame it.").foregroundStyle(.secondary)}
    }
    private func control(_ title:String,value:Double,range:ClosedRange<Double>,format:String,set:@escaping(Double)->Void)->some View {
        EditorNumericControl(title:title,value:Binding(get:{value},set:{set($0)}),range:range,format:format,onEditingChanged:{active in if active{store.beginGesture()}else{store.endGesture()}})
    }
    private func change(_ action:(inout VisualTransform)->Void){var next=visual;action(&next);store.setSelectedVisualTransform(next)}
}

struct ClipAudioControls:View {
    @ObservedObject var store:EditorStore
    let openMixer:()->Void
    private var hasAudio:Bool{guard let clip=store.selectedClip else{return false};return !store.selectedUsesOpacity && clip.freezeFrame == nil && clip.assetID != nil}
    var body:some View {
        VStack(alignment:.leading,spacing:22){
            if hasAudio {
                Text("Shape the sound").font(.title3.weight(.semibold))
                Button{store.editSelected{$0.audioEnabled = !($0.audioEnabled ?? true)}}label:{
                    HStack{Image(systemName:store.selectedClip?.audioEnabled == false ? "speaker.slash.fill":"speaker.wave.2.fill");Text(store.selectedClip?.audioEnabled == false ? "Sound off":"Sound on");Spacer()}.padding(13).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                }.buttonStyle(.plain).accessibilityLabel("Clip sound").accessibilityValue(store.selectedClip?.audioEnabled == false ? "Off":"On")
                EditorNumericControl(title:"Volume · dB",value:Binding(get:{store.selectedClip?.audio?.gainDB ?? 0},set:{value in store.editAudio{$0.gainDB=value}}),range:-96...24,step:0.1,format:"%.1f",onEditingChanged:gesture)
                fadeControl("Fade in",incoming:true)
                fadeControl("Fade out",incoming:false)
            }else{Text("Choose a video or audio clip to edit its sound.").foregroundStyle(.secondary)}
            Button(action:openMixer){Label("Open audio mixer",systemImage:"slider.vertical.3").frame(maxWidth:.infinity).padding(13).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
        }
    }
    private func fadeControl(_ label:String,incoming:Bool)->some View {
        EditorNumericControl(title:label+" · seconds",value:Binding(get:{fade(incoming)},set:{store.setFade($0,incoming:incoming)}),range:0...max(0.001,store.selectedClip?.duration.seconds ?? 1),step:0.01,format:"%.3f",onEditingChanged:gesture)
    }
    private func fade(_ incoming:Bool)->Double {
        guard let clip=store.selectedClip else{return 0}
        let envelope=clip.volume,offset=envelope.evaluationOffset,points=envelope.points.sorted{$0.time<$1.time}
        if incoming {
            guard envelope.value(at:.zero)==0,let next=points.first(where:{$0.time>offset && $0.value>0}) else{return 0}
            return min(clip.duration.seconds,(next.time-offset).seconds)
        }
        guard envelope.value(at:clip.duration)==0,let previous=points.last(where:{$0.time<offset+clip.duration && $0.value>0}) else{return 0}
        return max(0,(clip.duration+offset-previous.time).seconds)
    }
    private func gesture(_ active:Bool){if active{store.beginGesture()}else{store.endGesture()}}
}
