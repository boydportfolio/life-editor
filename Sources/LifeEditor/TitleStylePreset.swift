import Foundation
import LifeCore

/// Reusable text appearance only. It contains no words, cue intervals, clip
/// identities, media, effect instances, keyframes or source-clock offsets.
struct TitleStylePreset:Codable,Equatable,Identifiable {
    var id:UUID
    var name:String
    var fontSize:Double
    var style:TitleStyle
    init(id:UUID = UUID(),name:String,title:TitleContent){
        self.id=id;self.name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        fontSize=title.fontSize;style=title.style ?? .init()
    }
    func validate()throws {
        let trimmed=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !trimmed.isEmpty,trimmed==name,name.count<=80,!name.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{throw TitleStylePresetError.name}
        if let font=style.fontName {
            guard !font.isEmpty,font.utf8.count<=512,!font.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{throw TitleStylePresetError.appearance}
        }
        // Reuse document validation for all nested typography/background/color
        // limits. Missing font names are valid and must remain intact.
        let title=TitleContent(text:"Style",fontSize:fontSize,style:style)
        let candidate=ProjectDocument(sequence:.init(tracks:[.init(name:"Text",kind:.title,clips:[.init(duration:.init(value:1,timescale:1),title:title)])]))
        do{try candidate.validate()}catch{throw TitleStylePresetError.appearance}
    }
    func applying(to original:Clip)throws->Clip {
        try validate()
        guard var title=original.title else{throw TextPresetError.notTitle}
        let targetPosition=title.style ?? .init()
        var appearance=style
        appearance.x=targetPosition.x;appearance.y=targetPosition.y
        title.fontSize=fontSize;title.style=appearance
        var result=original;result.title=title
        return result
    }
}
enum TitleStylePresetError:LocalizedError {
    case name,appearance,malformed,version,limit,duplicate
    var errorDescription:String? {
        switch self {
        case .name:"Use a style name of 1–80 characters without line breaks."
        case .appearance:"This text style contains unsupported appearance settings."
        case .malformed:"Saved text styles could not be read. Existing style data has been kept."
        case .version:"These text styles were saved by a newer version of Life Editor."
        case .limit:"Keep up to 100 saved text styles."
        case .duplicate:"A saved text style already has this name."
        }
    }
}
enum TitleStylePresetStore {
    static let key="savedTitleAppearancePresets"
    private struct Envelope:Codable {var version:Int;var presets:[TitleStylePreset]}
    static func read(in defaults:UserDefaults = .standard)throws->[TitleStylePreset] {
        guard defaults.object(forKey:key) != nil else{return []}
        guard let data=defaults.data(forKey:key),data.count<=256_000 else{throw TitleStylePresetError.malformed}
        let envelope:Envelope
        do{envelope=try JSONDecoder().decode(Envelope.self,from:data)}catch{throw TitleStylePresetError.malformed}
        guard envelope.version==1 else{throw TitleStylePresetError.version}
        try validate(envelope.presets)
        return envelope.presets
    }
    static func write(_ presets:[TitleStylePreset],in defaults:UserDefaults = .standard)throws {
        // Recheck storage when saving because the inspector may have loaded an
        // older snapshot before another app version updated this preference.
        _ = try read(in:defaults)
        try validate(presets)
        let data=try JSONEncoder().encode(Envelope(version:1,presets:presets))
        guard data.count<=256_000 else{throw TitleStylePresetError.limit}
        defaults.set(data,forKey:key)
    }
    private static func validate(_ presets:[TitleStylePreset])throws {
        guard presets.count<=100,Set(presets.map(\.id)).count==presets.count else{throw TitleStylePresetError.limit}
        for preset in presets{try preset.validate()}
        let names=presets.map{$0.name.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))}
        guard Set(names).count==names.count else{throw TitleStylePresetError.duplicate}
    }
}

extension EditorStore {
    func applySavedTextStyle(_ preset:TitleStylePreset){
        guard let clip=selectedClip else{return}
        do{let result=try preset.applying(to:clip);editSelected{$0=result}}
        catch{self.error=error.localizedDescription}
    }
}
