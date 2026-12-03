import Foundation
import LifeCore
import LifeMedia

/// A local delivery recipe, independent of project contents and export ranges.
/// Nil dimensions/rate mean "use this project's settings".
struct ExportPreset:Codable,Equatable,Identifiable {
    var id:UUID
    var name:String
    private var formatName:String
    var width:Int?
    var height:Int?
    var rateNumerator:Int64?
    var rateDenominator:Int64?
    var videoBitRate:Int?
    var audioBitRate:Int
    var burnInCaptions:Bool
    init(id:UUID = UUID(),name:String,options:ExportOptions) {
        self.id=id;self.name=name.trimmingCharacters(in:.whitespacesAndNewlines)
        formatName=options.format.rawValue;width=options.width;height=options.height
        rateNumerator=options.frameRate?.numerator;rateDenominator=options.frameRate?.denominator
        videoBitRate=options.videoBitRate;audioBitRate=options.audioBitRate;burnInCaptions=options.burnInCaptions
    }
    func options()throws->ExportOptions {
        guard let format=ExportFormat(rawValue:formatName),(width==nil)==(height==nil),(rateNumerator==nil)==(rateDenominator==nil) else{throw ExportPresetError.malformed}
        var rate:FrameRate?
        if let rateNumerator,let rateDenominator{rate=try VideoConfiguration.rate(numerator:rateNumerator,denominator:rateDenominator)}
        let result=ExportOptions(format:format,width:width,height:height,frameRate:rate,burnInCaptions:burnInCaptions,videoBitRate:videoBitRate,audioBitRate:audioBitRate)
        try result.validate()
        return result
    }
    func validate()throws {
        let trimmed=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !trimmed.isEmpty,trimmed==name,name.count<=80,!name.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)}) else{throw ExportPresetError.name}
        _ = try options()
    }
}
enum ExportPresetError:LocalizedError {
    case malformed,version,name,tooMany,duplicate
    var errorDescription:String? {
        switch self {
        case .malformed:"Saved export presets could not be read. Existing preset data has been kept."
        case .version:"These export presets were saved by a newer version of Life Editor."
        case .name:"Give the preset a name of 1–80 characters without line breaks."
        case .tooMany:"Keep up to 100 export presets."
        case .duplicate:"A preset already has this name. Choose a different name."
        }
    }
}
enum ExportPresetStore {
    static let key="namedExportPresets"
    private static let maximumBytes=256_000
    private struct Envelope:Codable {var version:Int;var presets:[ExportPreset]}
    static func read(in defaults:UserDefaults = .standard)throws->[ExportPreset] {
        guard defaults.object(forKey:key) != nil else{return []}
        guard let data=defaults.data(forKey:key),data.count<=maximumBytes else{throw ExportPresetError.malformed}
        let envelope:Envelope
        do{envelope=try JSONDecoder().decode(Envelope.self,from:data)}catch{throw ExportPresetError.malformed}
        guard envelope.version==1 else{throw ExportPresetError.version}
        try validate(envelope.presets)
        return envelope.presets
    }
    static func write(_ presets:[ExportPreset],in defaults:UserDefaults = .standard)throws {
        // Recheck storage when saving because the inspector may have loaded an
        // older snapshot before another app version updated this preference.
        _ = try read(in:defaults)
        try validate(presets)
        let data=try JSONEncoder().encode(Envelope(version:1,presets:presets))
        guard data.count<=maximumBytes else{throw ExportPresetError.tooMany}
        defaults.set(data,forKey:key)
    }
    private static func validate(_ presets:[ExportPreset])throws {
        guard presets.count<=100,Set(presets.map(\.id)).count==presets.count else{throw ExportPresetError.tooMany}
        for preset in presets{try preset.validate()}
        let names=presets.map{$0.name.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))}
        guard Set(names).count==names.count else{throw ExportPresetError.duplicate}
    }
}

/// Export ranges are checked before conversion to rational sample times, so an
/// out-of-bounds value can never silently become an endpoint via store.time().
enum ExportRangeConfiguration {
    static func custom(start:Double,end:Double,sequenceDuration:RationalTime)throws->(start:RationalTime,duration:RationalTime) {
        guard start.isFinite,end.isFinite,start>=0,end>start,end<=sequenceDuration.seconds,end<=86400 else{throw MediaError.invalidRange("Choose an export range inside the sequence with end after start.")}
        let first=RationalTime(value:Int64((start*48000).rounded()),timescale:48000)
        let last=end==sequenceDuration.seconds ? sequenceDuration:RationalTime(value:Int64((end*48000).rounded()),timescale:48000)
        let length=try last.checkedSubtracting(first)
        guard length > .zero,last<=sequenceDuration else{throw MediaError.invalidRange("The export range must contain at least one audio sample and stay inside the sequence.")}
        return (first,length)
    }
}
