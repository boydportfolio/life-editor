import Foundation
import LifeCore

/// Local transform keys only: no clip/media identity, source clock or static flips.
struct MotionPreset:Codable,Equatable,Identifiable {
    var id:UUID
    var name:String
    var keys:[VisualKeyframe]
    init(id:UUID=UUID(),name:String,clip:Clip)throws {
        self.id=id;self.name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let animation=clip.visualAnimation,animation.isValid else{throw MotionPresetError.keys}
        let visible=try animation.keyframes.compactMap{key->(VisualKeyframe,RationalTime)? in
            let local=try animation.localTime(for:key)
            return local >= .zero && local<=clip.duration ? (key,local):nil
        }
        guard let first=visible.first else{throw MotionPresetError.keys}
        keys=try visible.map{key,local in
            VisualKeyframe(time:try local.checkedSubtracting(first.1),visual:clip.visualTransform(at:local),interpolation:key.interpolation)
        }
        try validate()
    }
    func validate()throws {
        guard !name.isEmpty,name==name.trimmingCharacters(in:.whitespacesAndNewlines),name.count<=80,
              !name.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{throw MotionPresetError.name}
        guard keys.first?.time == .zero,VisualAnimation(keyframes:keys).isValid else{throw MotionPresetError.keys}
    }
    func applying(to original:Clip,at local:RationalTime)throws->Clip {
        try validate()
        guard local >= .zero,local<=original.duration,let last=keys.last,
              try local.checkedAdding(last.time)<=original.duration else{throw MotionPresetError.duration}
        let copied=VisualAnimation(keyframes:keys)
        var animation=original.visualAnimation ?? .init(keyframes:[])
        for key in keys {
            let at=try local.checkedAdding(key.time)
            try animation.setKey(at:at,visual:copied.transform(at:key.time,base:.init()))
            let clock=try animation.elapsedTime(at:at)
            guard let index=animation.keyframes.firstIndex(where:{$0.time==clock}) else{throw MotionPresetError.keys}
            animation.keyframes[index].id=UUID()
            animation.keyframes[index].interpolation=key.interpolation
        }
        guard animation.isValid else{throw MotionPresetError.keys}
        var result=original;result.visualAnimation=animation
        return result
    }
}

enum MotionPresetError:LocalizedError {
    case name,keys,duration,context,malformed,version,limit,duplicate
    var errorDescription:String? {
        switch self {
        case .name:"Use a motion name of 1–80 characters without line breaks."
        case .keys:"Save valid visible transform keys to create a motion preset."
        case .duration:"This motion does not fit after the playhead. Move earlier or extend the clip."
        case .context:"Select an unlocked visual clip and move the playhead inside it before applying motion."
        case .malformed:"Saved motion could not be read. Existing preset data has been kept."
        case .version:"These motion presets were saved by a newer version of Life Editor."
        case .limit:"Keep up to 100 motion presets within 1 MB."
        case .duplicate:"A saved motion preset already has this name."
        }
    }
}

enum MotionPresetStore {
    static let key="savedMotionPresets"
    static let maximumBytes=1_048_576
    private struct Envelope:Codable {var version:Int;var presets:[MotionPreset]}
    static func read(in defaults:UserDefaults = .standard)throws->[MotionPreset] {
        guard defaults.object(forKey:key) != nil else{return []}
        guard let data=defaults.data(forKey:key),data.count<=maximumBytes else{throw MotionPresetError.malformed}
        let envelope:Envelope
        do{envelope=try JSONDecoder().decode(Envelope.self,from:data)}catch{throw MotionPresetError.malformed}
        guard envelope.version==1 else{throw MotionPresetError.version}
        try validate(envelope.presets)
        return envelope.presets
    }
    static func write(_ presets:[MotionPreset],in defaults:UserDefaults = .standard)throws {
        // Never overwrite data this version cannot safely understand.
        _ = try read(in:defaults)
        try validate(presets)
        let data=try JSONEncoder().encode(Envelope(version:1,presets:presets))
        guard data.count<=maximumBytes else{throw MotionPresetError.limit}
        defaults.set(data,forKey:key)
    }
    private static func validate(_ presets:[MotionPreset])throws {
        guard presets.count<=100,Set(presets.map(\.id)).count==presets.count else{throw MotionPresetError.limit}
        for preset in presets{try preset.validate()}
        let names=presets.map{$0.name.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))}
        guard Set(names).count==names.count else{throw MotionPresetError.duplicate}
    }
}

struct MotionPresetApplicationContext {
    var document:ProjectDocument
    var clipID:UUID
    var local:RationalTime
}

extension EditorStore {
    var motionPresetApplicationContext:MotionPresetApplicationContext? {
        guard !terminating,!(playing && switchArmed),placementProposal==nil,let clip=selectedClip,let local=selectedVisualLocalTime,
              !document.sequence.tracks.contains(where:{$0.isLocked && $0.clips.contains{$0.id==clip.id}}) else{return nil}
        return .init(document:document,clipID:clip.id,local:local)
    }
    @discardableResult func applySavedMotionPreset(_ preset:MotionPreset,context:MotionPresetApplicationContext?=nil)->Bool {
        guard let current=motionPresetApplicationContext,let clip=selectedClip else{error=MotionPresetError.context.localizedDescription;return false}
        if let context {
            guard context.document==current.document,context.clipID==current.clipID,context.local==current.local else{
                error="The project, selection or playhead changed. Choose the motion again.";return false
            }
        }
        do {
            let changed=try preset.applying(to:clip,at:current.local)
            editSelected{$0=changed}
            return selectedClip==changed
        }catch{self.error=error.localizedDescription;return false}
    }
}
