import Foundation

/// Explicit saved output attenuation, separate from clip DSP and monitor volume.
/// Attenuation is distributed over the linear input mix, so it is equivalent to
/// scaling the sum without relying on unsupported AVAudioMix gains above unity.
public enum MasterAudio {
    public static let gainRange:ClosedRange<Double> = -60...0
    public static func gainDB(in settings:ProjectSettings)->Double {settings.masterGainDB ?? 0}
    public static func linearGain(in settings:ProjectSettings)->Double {pow(10,gainDB(in:settings)/20)}
    public static func settingGain(_ value:Double,in document:ProjectDocument)throws->ProjectDocument {
        guard value.isFinite,gainRange.contains(value) else{throw MasterAudioError.invalidGain}
        var result=document
        result.sequence.settings.masterGainDB=value==0 ? nil:value
        try result.validate()
        return result
    }
    /// Measurements already include the currently saved output attenuation.
    /// This proposal never edits or processes audio until explicitly applied.
    public static func loudnessSuggestion(measurement:AudioMeasurement,currentGainDB:Double,
                                         targetLUFS:Double = -14,preserveHeadroom:Bool = true,
                                         peakCeilingDBFS:Double = -1)throws->MasterLoudnessSuggestion {
        guard currentGainDB.isFinite,gainRange.contains(currentGainDB),targetLUFS.isFinite,(-36 ... -5).contains(targetLUFS),
              peakCeilingDBFS.isFinite,(-12...0).contains(peakCeilingDBFS) else{throw MasterAudioError.invalidTarget}
        guard measurement.sampleCount>0,measurement.peakDBFS.isFinite,
              let loudness=measurement.loudnessLUFS,loudness.isFinite else{throw MasterAudioError.silentMix}
        let requested=currentGainDB+targetLUFS-loudness
        let measuredCeilingPeak=measurement.truePeakDBTP ?? measurement.peakDBFS
        guard measuredCeilingPeak.isFinite else{throw MasterAudioError.silentMix}
        let peakLimit=currentGainDB+peakCeilingDBFS-measuredCeilingPeak
        let bounded=min(gainRange.upperBound,max(gainRange.lowerBound,requested))
        let limited=preserveHeadroom ? min(bounded,max(gainRange.lowerBound,peakLimit)):bounded
        let adjustment=limited-currentGainDB
        return .init(measuredLUFS:loudness,measuredPeakDBFS:measurement.peakDBFS,targetLUFS:targetLUFS,
                     resultingGainDB:limited,gainAdjustmentDB:adjustment,expectedLUFS:loudness+adjustment,
                     expectedPeakDBFS:measurement.peakDBFS+adjustment,
                     limitedByGainRange:abs(bounded-requested)>0.000001,
                     limitedByPeak:preserveHeadroom && limited<bounded-0.000001,
                     peakCeilingDBFS:preserveHeadroom ? peakCeilingDBFS:nil,
                     expectedTruePeakDBTP:measurement.truePeakDBTP.map{$0+adjustment})
    }
}

public struct MasterLoudnessSuggestion:Equatable,Sendable {
    public let measuredLUFS:Double
    public let measuredPeakDBFS:Double
    public let targetLUFS:Double
    public let resultingGainDB:Double
    public let gainAdjustmentDB:Double
    public let expectedLUFS:Double
    public let expectedPeakDBFS:Double
    public let limitedByGainRange:Bool
    public let limitedByPeak:Bool
    public let peakCeilingDBFS:Double?
    public let expectedTruePeakDBTP:Double?

    public func verified(using measurement:AudioMeasurement)throws->Self {
        guard let loudness=measurement.loudnessLUFS,loudness.isFinite,
              measurement.peakDBFS.isFinite else{throw MasterAudioError.silentMix}
        return .init(measuredLUFS:measuredLUFS,measuredPeakDBFS:measuredPeakDBFS,
                     targetLUFS:targetLUFS,resultingGainDB:resultingGainDB,gainAdjustmentDB:gainAdjustmentDB,
                     expectedLUFS:loudness,expectedPeakDBFS:measurement.peakDBFS,
                     limitedByGainRange:limitedByGainRange,limitedByPeak:limitedByPeak,
                     peakCeilingDBFS:peakCeilingDBFS,expectedTruePeakDBTP:measurement.truePeakDBTP)
    }
    public var exceedsPeakCeiling:Bool {
        guard let peakCeilingDBFS else{return false}
        return (expectedTruePeakDBTP ?? expectedPeakDBFS)>peakCeilingDBFS+0.001
    }
}
public enum MasterAudioError:Error,LocalizedError,Equatable {
    case invalidGain,invalidTarget,silentMix,stale
    public var errorDescription:String? {
        switch self {
        case .invalidGain:return "Master output supports attenuation from −60 to 0 dB."
        case .invalidTarget:return "Choose a loudness target from −36 to −5 LUFS and a true-peak ceiling from −12 to 0 dBTP."
        case .silentMix:return "The mix has no measurable loudness. Add audible audio before matching a target."
        case .stale:return "The mix changed. Measure the loudness target again."
        }
    }
}
