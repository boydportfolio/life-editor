import Foundation
import LifeCore
import LifeMedia

/// Validated settings shared by preferences, new projects and delivery controls.
/// Reading defaults never changes an existing project.
enum EditorPreferences {
    static func bool(_ key:String, default fallback:Bool, in defaults:UserDefaults = .standard)->Bool {
        defaults.object(forKey:key) == nil ? fallback:defaults.bool(forKey:key)
    }
    static func number(_ key:String, default fallback:Double, range:ClosedRange<Double>, in defaults:UserDefaults = .standard)->Double {
        guard let value=defaults.object(forKey:key) as? Double,value.isFinite,range.contains(value) else{return fallback}
        return value
    }
    static func autosaveEnabled(in defaults:UserDefaults = .standard)->Bool {bool("autosaveEnabled",default:true,in:defaults)}
    static func autosaveDelay(in defaults:UserDefaults = .standard)->Double {number("autosaveDelay",default:2,range:1...300,in:defaults)}
    static func useProxies(in defaults:UserDefaults = .standard)->Bool {bool("previewUseProxies",default:true,in:defaults)}
    static func libraryOnlyImport(in defaults:UserDefaults = .standard)->Bool {bool("libraryOnlyImport",default:true,in:defaults)}
    static func stillDuration(in defaults:UserDefaults = .standard)->Double {number("defaultStillDuration",default:5,range:0.04...3600,in:defaults)}
    static func initialProjectSettings(in defaults:UserDefaults = .standard)->ProjectSettings {
        let width=Int(number("newProjectWidth",default:1920,range:2...16384,in:defaults))
        let height=Int(number("newProjectHeight",default:1080,range:2...16384,in:defaults))
        let resolutionValid=(try? VideoConfiguration.dimensions(width:width,height:height)) != nil
        let n=Int64(number("newProjectRateNumerator",default:30,range:1...240000,in:defaults))
        let d=Int64(number("newProjectRateDenominator",default:1,range:1...1001,in:defaults))
        let rate=(try? VideoConfiguration.rate(numerator:n,denominator:d)) ?? FrameRate()
        let automatic=bool("newProjectMatchSource",default:true,in:defaults)
        return ProjectSettings(width:resolutionValid ? width:1920,height:resolutionValid ? height:1080,frameRate:rate,canvasIsExplicit:automatic ? nil:true,frameRateIsExplicit:automatic ? nil:true)
    }
    static func previewMonitorVolume(in defaults:UserDefaults = .standard)->Double {number("previewMonitorVolume",default:1,range:0...1,in:defaults)}
    static func timelineSnapTolerance(in defaults:UserDefaults = .standard)->Double {number("timelineSnapTolerance",default:8,range:2...24,in:defaults)}
    static var exportFormat:ExportFormat {ExportFormat(rawValue:UserDefaults.standard.string(forKey:"defaultExportFormat") ?? "") ?? .h264}
    static var burnInCaptions:Bool {bool("defaultBurnInCaptions",default:true)}
    static var videoBitRate:Int? {
        guard bool("exportCustomBitRate",default:false) else{return nil}
        return Int(number("exportVideoMbps",default:16,range:0.1...1000)*1_000_000)
    }
    static var audioBitRate:Int {Int(number("exportAudioKbps",default:192,range:64...512)*1000)}
}

struct VideoResolutionPreset:Identifiable,Equatable {
    let id:String
    let width:Int
    let height:Int
    var label:String {"\(id) · \(width) × \(height)"}
    static let all:[Self]=[
        .init(id:"VGA",width:640,height:480),.init(id:"NTSC SD",width:720,height:480),.init(id:"PAL SD",width:720,height:576),
        .init(id:"HD 720p",width:1280,height:720),.init(id:"Full HD",width:1920,height:1080),.init(id:"QHD",width:2560,height:1440),
        .init(id:"DCI 2K",width:2048,height:1080),.init(id:"UHD 4K",width:3840,height:2160),.init(id:"DCI 4K",width:4096,height:2160),
        .init(id:"5K",width:5120,height:2880),.init(id:"6K",width:6144,height:3456),.init(id:"UHD 8K",width:7680,height:4320),
        .init(id:"Portrait HD",width:720,height:1280),.init(id:"Portrait Full HD",width:1080,height:1920),.init(id:"Portrait 4K",width:2160,height:3840),
        .init(id:"Square HD",width:1080,height:1080),.init(id:"Square 2K",width:2048,height:2048),.init(id:"Social 4:5",width:1080,height:1350),
        .init(id:"Cinema 2.39 HD",width:1920,height:804),.init(id:"Cinema 2.39 UHD",width:3840,height:1608)
    ]
}
struct VideoRatePreset:Identifiable {
    let id:String
    let numerator:Int64
    let denominator:Int64
    var rate:FrameRate {.init(numerator:numerator,denominator:denominator)}
    static let all:[Self]=[
        .init(id:"23.976",numerator:24000,denominator:1001),.init(id:"24",numerator:24,denominator:1),.init(id:"25",numerator:25,denominator:1),
        .init(id:"29.97",numerator:30000,denominator:1001),.init(id:"30",numerator:30,denominator:1),.init(id:"48",numerator:48,denominator:1),
        .init(id:"50",numerator:50,denominator:1),.init(id:"59.94",numerator:60000,denominator:1001),.init(id:"60",numerator:60,denominator:1),
        .init(id:"100",numerator:100,denominator:1),.init(id:"119.88",numerator:120000,denominator:1001),.init(id:"120",numerator:120,denominator:1),
        .init(id:"240",numerator:240,denominator:1)
    ]
}
enum VideoConfigurationError:LocalizedError {
    case dimensions,evenDimensions,frameRate,pixelBudget
    var errorDescription:String? {
        switch self {
        case .dimensions:"Width and height must each be between 2 and 16,384 pixels."
        case .pixelBudget:"The canvas must contain no more than 33,554,432 pixels (standard 8K is supported)."
        case .evenDimensions:"Video export requires an even width and height."
        case .frameRate:"Use a positive frame-rate numerator up to 240,000 and denominator up to 1,001, with a rate no greater than 240 fps."
        }
    }
}
enum VideoConfiguration {
    static func dimensions(width:Int,height:Int,forExport:Bool = false)throws {
        guard (2...16384).contains(width),(2...16384).contains(height) else{throw VideoConfigurationError.dimensions}
        guard width*height<=33_554_432 else{throw VideoConfigurationError.pixelBudget}
        if forExport && (width%2 != 0 || height%2 != 0){throw VideoConfigurationError.evenDimensions}
    }
    static func rate(numerator:Int64,denominator:Int64)throws->FrameRate {
        guard (1...240000).contains(numerator),(1...1001).contains(denominator),Double(numerator)/Double(denominator)<=240 else{throw VideoConfigurationError.frameRate}
        return .init(numerator:numerator,denominator:denominator)
    }
}
