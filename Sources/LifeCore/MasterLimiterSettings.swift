import Foundation

/// Explicit processing of the summed project mix, after saved master gain.
/// Nil project settings or disabled processing retain the legacy linear mix.
public struct MasterLimiterSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var ceilingDBTP: Double
    public var releaseMS: Double
    public init(isEnabled: Bool = false, ceilingDBTP: Double = -1, releaseMS: Double = 50) {
        self.isEnabled = isEnabled; self.ceilingDBTP = ceilingDBTP; self.releaseMS = releaseMS
    }
    public var isValid: Bool {
        ceilingDBTP.isFinite && releaseMS.isFinite && (-12...0).contains(ceilingDBTP) && (10...1000).contains(releaseMS)
    }
    public static func setting(_ settings: Self?, in document: ProjectDocument) throws -> ProjectDocument {
        guard settings?.isValid ?? true else { throw MasterLimiterError.invalidSettings }
        var result = document; result.sequence.settings.masterLimiter = settings
        try result.validate(); return result
    }
}

public enum MasterLimiterError: Error, LocalizedError, Equatable {
    case invalidSettings
    public var errorDescription: String? {
        "Choose a master ceiling from −12 to 0 dBTP and release from 10 to 1000 ms."
    }
}
