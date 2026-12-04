import AppKit
import LifeCore

extension EditorStore {
    var selectedIsAdjustment:Bool{document.sequence.tracks.contains{$0.kind == .adjustment && $0.clips.contains{$0.id==selection}}}
    var selectionIncludesAdjustment:Bool{
        let ids=selectedIDs.union(selection.map{[$0]} ?? [])
        return document.sequence.tracks.contains{$0.kind == .adjustment && $0.clips.contains{ids.contains($0.id)}}
    }
    var selectedAcceptsVisualEffects:Bool {
        guard let clip=selectedClip else{return false}
        return selectedIsAdjustment || clip.title != nil || clip.graphic != nil || document.assets.contains{$0.id==clip.assetID && $0.kind != .audio}
    }
    func addAdjustmentLayer(){
        do{
            let start=try document.sequence.settings.frameRate.checkedQuantized(playheadTime)
            let remaining=try document.sequence.duration.checkedSubtracting(start)
            let frame=document.sequence.settings.frameRate.frameDuration
            let duration=remaining>=frame ? remaining:RationalTime(value:3,timescale:1)
            let oldIDs=Set(document.sequence.tracks.flatMap(\.clips).map(\.id))
            let candidate=try AdjustmentLayers.adding(at:start,duration:duration,in:document)
            replace(candidate)
            guard document==candidate,let added=document.sequence.tracks.flatMap(\.clips).first(where:{!oldIDs.contains($0.id)}) else{return}
            selectedTransition=nil;selection=added.id;automationLane = .opacity;selectedAutomationPoint=nil;panel = .effects
        }catch{self.error=error.localizedDescription}
    }
    func setAdjustmentDuration(_ seconds:Double){
        guard selectedIsAdjustment,let clip=selectedClip,seconds.isFinite,seconds>0,seconds<=86400 else{error="Enter a positive duration up to 24 hours.";return}
        do{let duration=try document.sequence.settings.frameRate.checkedQuantized(.init(value:Int64((seconds*48000).rounded()),timescale:48000));guard duration>=document.sequence.settings.frameRate.frameDuration else{error="Use at least one project frame.";return};apply(.trim(clipID:clip.id,start:clip.start,end:try clip.start.checkedAdding(duration)))}catch{self.error=error.localizedDescription}
    }
    func setEffectEnabled(id:UUID,enabled:Bool){editSelected{clip in if let index=clip.effects?.firstIndex(where:{$0.id==id}){clip.effects?[index].isEnabled=enabled}}}
    func resetAdjustments(){editSelected{$0.effects?.removeAll{$0.stableID.hasPrefix("life.adjust.")}}}
    static var effectSettingsPasteboardType:NSPasteboard.PasteboardType{.init("org.lifeeditor.effect-settings.v2")}
    func copyEffectSettings(to pasteboard:NSPasteboard = .general){
        guard selectedAcceptsVisualEffects else{return}
        do{
            try document.validate()
            let effects=selectedClip?.effects ?? []
            guard effects.count<=256 else{throw EffectClipboardError.invalid}
            let data=try JSONEncoder().encode(EffectSettingsClipboard(effects:effects))
            guard data.count<=8*1024*1024 else{throw EffectClipboardError.tooLarge}
            pasteboard.clearContents()
            guard pasteboard.setData(data,forType:Self.effectSettingsPasteboardType) else{throw EffectClipboardError.invalid}
        }catch{self.error=error.localizedDescription}
    }
    func pasteEffectSettings(from pasteboard:NSPasteboard = .general){
        guard selectedAcceptsVisualEffects,!terminating,!busy,placementProposal==nil,!(playing && switchArmed) else{return}
        do{
            let modern=pasteboard.data(forType:Self.effectSettingsPasteboardType)
            guard let data=modern ?? pasteboard.data(forType:.init("org.lifeeditor.effect-settings")),data.count<=8*1024*1024 else{throw EffectClipboardError.invalid}
            let payload=try JSONDecoder().decode(EffectSettingsClipboard.self,from:data)
            guard payload.effects.count<=256 else{throw EffectClipboardError.invalid}
            if modern != nil {
                guard payload.version==2,let version=payload.projectVersion,(1...ProjectDocument.currentVersion).contains(version),
                      version>=21 || payload.effects.allSatisfy({$0.cubeLUT==nil && $0.stableID != CubeLUT.stableID}) else{throw EffectClipboardError.invalid}
            }else{
                guard payload.version==1,payload.effects.allSatisfy({$0.cubeLUT==nil && $0.stableID != CubeLUT.stableID}) else{throw EffectClipboardError.invalid}
            }
            let effects=payload.effects.map{effect in var effect=effect;effect.id=UUID();return effect}
            editSelected{$0.effects=effects}
        }catch{self.error=error.localizedDescription}
    }
}
private struct EffectSettingsClipboard:Codable{var version=2;var projectVersion:Int?=ProjectDocument.currentVersion;var effects:[EffectInstance]}
private enum EffectClipboardError:LocalizedError{
    case invalid,tooLarge
    var errorDescription:String?{switch self{case .invalid:"These effect settings are invalid or require a newer Life Editor.";case .tooLarge:"Copy fewer effects at once (8 MB maximum)."}}
}
