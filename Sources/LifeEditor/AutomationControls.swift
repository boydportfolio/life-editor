import SwiftUI
import LifeCore

enum AutomationLane:String,CaseIterable { case volume,opacity
    var maximumValue:Double { self == .volume ? AudioSettings.maximumLinearGain:1 }
    var label:String { self == .volume ? "Volume":"Opacity" }
}
enum AutomationScale {
    static func position(_ value:Double,lane:AutomationLane)->Double {
        guard value > 0 else { return 0 }
        return lane == .volume ? min(1,max(0,(20*log10(value)+60)/84)):min(1,value)
    }
    static func value(_ position:Double,lane:AutomationLane)->Double {
        let fraction=min(1,max(0,position))
        return lane == .volume ? (fraction <= 0 ? 0:pow(10,(fraction*84-60)/20)):fraction
    }
    static func label(_ value:Double,lane:AutomationLane)->String {
        lane == .volume ? (value <= 0 ? "−∞ dB":String(format:"%.1f dB",20*log10(value))):String(format:"%.0f%%",value*100)
    }
    static func parse(_ text:String,lane:AutomationLane)->Double? {
        let normalized=text.trimmingCharacters(in:.whitespacesAndNewlines).lowercased().replacingOccurrences(of:"−",with:"-")
        if lane == .volume && ["-∞","-inf","silence"].contains(normalized) { return 0 }
        guard let number=Double(normalized),number.isFinite else { return nil }
        if lane == .volume { return (-96...24).contains(number) ? pow(10,number/20):nil }
        return (0...100).contains(number) ? number/100:nil
    }
    static func field(_ value:Double,lane:AutomationLane)->String { lane == .volume ? (value <= 0 ? "−∞":String(format:"%.1f",20*log10(value))):String(format:"%.1f",value*100) }
}
struct AutomationControls:View {
    @ObservedObject var store:EditorStore
    private var level:Double {
        let value=store.currentAutomationEnvelope.baseValue
        return store.automationLane == .volume ? (value>0 ? 20*log10(value):-96):value*100
    }
    private var levelRange:ClosedRange<Double>{store.automationLane == .volume ? -96...24:0...100}
    private func effectiveValue(_ value:Double)->Double{store.automationLane == .volume ? pow(10,value/20):value/100}
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            Text("Volume & opacity").font(.headline)
            if store.selectedIsAdjustment{Text("Opacity").font(.caption).foregroundStyle(.secondary)}
            else{
                HStack(spacing:8){
                    ForEach(AutomationLane.allCases,id:\.self){lane in
                        ClipToolButton(title:lane.label,symbol:lane == .volume ? "speaker.wave.2":"circle.lefthalf.filled",selected:store.automationLane==lane){store.automationLane=lane;store.selectedAutomationPoint=nil}
                    }
                }.accessibilityLabel("Automation lane")
            }
            EditorNumericControl(title:store.automationLane == .volume ? "Overall volume · dB":"Overall opacity · %",value:Binding(get:{level},set:{store.setAutomationBase(effectiveValue($0))}),range:levelRange,step:0.1,format:"%.1f",onEditingChanged:gesture)
            action(store.automationLane == .volume ? "Silence":"Zero opacity",symbol:store.automationLane == .volume ? "speaker.slash":"eye.slash"){store.setAutomationBase(0)}
            EditorNumericControl(title:"Fade in · seconds",value:Binding(get:{store.automationFadeDuration(incoming:true)},set:{store.setLaneFade($0,incoming:true)}),range:0...max(0.001,store.selectedClip?.duration.seconds ?? 1),format:"%.3f",onEditingChanged:gesture)
            EditorNumericControl(title:"Fade out · seconds",value:Binding(get:{store.automationFadeDuration(incoming:false)},set:{store.setLaneFade($0,incoming:false)}),range:0...max(0.001,store.selectedClip?.duration.seconds ?? 1),format:"%.3f",onEditingChanged:gesture)
            LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible()),GridItem(.flexible())],spacing:6){
                action("Previous",symbol:"backward.end"){store.selectAdjacentAutomationPoint(-1)}.keyboardShortcut("[",modifiers:.option)
                action("Add point",symbol:"plus.diamond"){store.addAutomationPoint(at:store.playhead)}
                action("Next",symbol:"forward.end"){store.selectAdjacentAutomationPoint(1)}.keyboardShortcut("]",modifiers:.option)
                action("Select all",symbol:"checkmark.circle"){store.selectAllVisibleAutomationPoints()}.disabled(store.visibleAutomationPoints.isEmpty).keyboardShortcut("a",modifiers:[.command,.option])
                action("Copy selected",symbol:"doc.on.doc"){store.copyAutomationPoint()}.disabled(store.currentAutomationPoint==nil).keyboardShortcut("c",modifiers:[.command,.option])
                action("Copy visible",symbol:"square.on.square"){store.copyVisibleAutomationPoints()}.disabled(store.visibleAutomationPoints.isEmpty).keyboardShortcut("c",modifiers:[.command,.option,.shift])
                action("Paste",symbol:"doc.on.clipboard"){store.pasteAutomationPoints()}.disabled(store.selectedClip==nil || store.placementProposal != nil).keyboardShortcut("v",modifiers:[.command,.option])
                action("Delete",symbol:"trash",action:store.deleteAutomationPoint).disabled(store.currentAutomationPoint==nil)
            }
            if store.selectedVisibleAutomationPoints.count>1 {
                Text("\(store.selectedVisibleAutomationPoints.count) selected points").font(.caption).foregroundStyle(.secondary)
                if store.selectedVisibleAutomationPoints.contains(where:{$0.interpolation != store.currentAutomationPoint?.interpolation}){Text("Mixed curves").font(.caption).foregroundStyle(.secondary)}
            }
            if let point=store.currentAutomationPoint,let clip=store.selectedClip {
                EditorNumericControl(title:"Point time · seconds",value:Binding(get:{store.automationLocalTime(point)},set:{store.updateAutomationPoint(id:point.id,sequenceTime:clip.start.seconds+$0)}),range:0...max(0.001,clip.duration.seconds),step:store.document.sequence.settings.frameRate.frameDuration.seconds,format:"%.5f",onEditingChanged:gesture)
                EditorNumericControl(title:store.automationLane == .volume ? "Point volume · dB":"Point opacity · %",value:Binding(get:{let value=point.value*store.currentAutomationEnvelope.baseValue;return store.automationLane == .volume ? (value>0 ? 20*log10(value):-96):value*100},set:{store.updateAutomationPoint(id:point.id,effectiveValue:effectiveValue($0))}),range:levelRange,step:0.1,format:"%.1f",onEditingChanged:gesture)
                HStack(spacing:6){
                    ForEach([Interpolation.linear,.eased,.hold],id:\.rawValue){curve in
                        Button{store.updateAutomationPoint(id:point.id,interpolation:curve)}label:{
                            Text(curve == .eased ? "Ease":curve.rawValue.capitalized).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(10)
                                .background(point.interpolation==curve ? Color.accentColor.opacity(0.22):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain).accessibilityLabel("\(curve.rawValue) automation curve").accessibilityAddTraits(point.interpolation==curve ? .isSelected:[])
                    }
                }.accessibilityLabel("Automation curve after selected point")
            }
        }.font(.system(size:12))
            .onAppear{if store.selectedIsAdjustment{store.automationLane = .opacity}}
            .onChange(of:store.selection){if store.selectedIsAdjustment{store.automationLane = .opacity}}
    }
    private func gesture(_ active:Bool){if active{store.beginGesture()}else{store.endGesture()}}
    private func action(_ title:String,symbol:String,action:@escaping()->Void)->some View {
        Button(action:action){VStack(spacing:5){Image(systemName:symbol);Text(title).font(.caption2).lineLimit(2)}.frame(maxWidth:.infinity,minHeight:44).padding(5).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:9))}.buttonStyle(.plain).accessibilityLabel(title)
    }
}
