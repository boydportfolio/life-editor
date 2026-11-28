import Foundation

public enum AudioRetimingOperation: Codable, Equatable, Sendable {
    case reverse
    /// Rate varies linearly over output time. This is varispeed: pitch changes with rate.
    case speedRamp(startRate:Double,endRate:Double)
    public var isValid:Bool {
        switch self {
        case .reverse:return true
        case .speedRamp(let start,let end):return start.isFinite && end.isFinite && (0.25...4).contains(start) && (0.25...4).contains(end)
        }
    }
    public var label:String {switch self{case .reverse:return "Reverse";case .speedRamp:return "Speed Ramp"}}
    public func outputFrameCount(sourceFrames:Int64)throws->Int64 {
        guard isValid,sourceFrames>0,sourceFrames<=3600*48000 else{throw DerivedMediaError.invalidOperation}
        switch self {
        case .reverse:return sourceFrames
        case .speedRamp(let start,let end):return Int64((Double(sourceFrames)*2/(start+end)).rounded())
        }
    }
    /// Source sample position for an output sample; integral of the continuously varying rate.
    public func sourcePosition(outputFrame:Int64,sourceFrames:Int64,outputFrames:Int64)->Double {
        switch self {
        case .reverse:return Double(sourceFrames-1-outputFrame)
        case .speedRamp(let start,let end):
            let u=Double(outputFrame)/Double(max(1,outputFrames))
            return Double(sourceFrames)*(start*u+(end-start)*u*u/2)/((start+end)/2)
        }
    }
}

/// The native WAV is required media, not a disposable preview. The original asset
/// remains registered so rates can be edited again without repeatedly resampling.
public struct DerivedMediaRecipe: Codable, Equatable, Sendable {
    public var sourceAssetID:UUID
    public var sourceStart:RationalTime
    public var sourceDuration:RationalTime
    public var operation:AudioRetimingOperation
    public init(sourceAssetID:UUID,sourceStart:RationalTime,sourceDuration:RationalTime,operation:AudioRetimingOperation) {
        self.sourceAssetID=sourceAssetID;self.sourceStart=sourceStart;self.sourceDuration=sourceDuration;self.operation=operation
    }
    public var sourceFrameCount:Int64 {Int64((sourceDuration.seconds*48000).rounded())}
    public var outputDuration:RationalTime? {
        guard sourceDuration.seconds.isFinite,sourceDuration.seconds>0,sourceDuration.seconds<=3600,
              let count=try? operation.outputFrameCount(sourceFrames:sourceFrameCount),count>0 else{return nil}
        return .init(value:count,timescale:48000)
    }
    public func validate(source:MediaAsset)throws {
        guard source.id==sourceAssetID,source.kind != .image,source.derivation==nil,
              sourceStart >= .zero,sourceDuration > .zero,sourceStart.timescale<=1_000_000_000,
              sourceDuration.timescale<=1_000_000_000,sourceDuration.seconds<=3600,
              try sourceStart.checkedAdding(sourceDuration)<=source.duration,
              operation.isValid,outputDuration != nil else{throw DerivedMediaError.invalidOperation}
    }
}

public enum DerivedMediaError:Error,LocalizedError,Equatable {
    case audioOnly, linked, multicam, styled, sourceMarkers, trimmedDerivative, invalidOperation, missingPreparation, stale
    public var errorDescription:String? {
        switch self {
        case .audioOnly:return "Select an ordinary audio clip at 1× speed. Detach video audio first."
        case .linked:return "Ungroup and unlink this clip before preparing reverse or a speed ramp."
        case .multicam:return "Prepare reverse and speed ramps outside multicam groups."
        case .styled:return "Remove effects, motion and transitions before preparing this audio. Volume, fades and audio settings are preserved."
        case .sourceMarkers:return "Remove source-anchored markers from this clip before changing its source clock."
        case .trimmedDerivative:return "Use the complete prepared clip to edit its reverse or speed-ramp settings. Undo its trim or split first."
        case .invalidOperation:return "Choose rates from 0.25× to 4× and a source window no longer than one hour."
        case .missingPreparation:return "This edit requires its prepared audio file. Relink the prepared WAV, or regenerate it from the original recording."
        case .stale:return "The project changed. Prepare this edit again."
        }
    }
}

public enum DerivedMediaEditing {
    public static func recipe(clipID:UUID,operation:AudioRetimingOperation,in document:ProjectDocument)throws->DerivedMediaRecipe {
        try document.validate()
        guard let track=document.sequence.tracks.first(where:{$0.clips.contains(where:{$0.id==clipID})}),
              let clip=track.clips.first(where:{$0.id==clipID}) else{throw DocumentError.clipNotFound}
        guard !track.isLocked else{throw DocumentError.lockedTrack}
        guard track.kind == .audio,clip.speed==1,clip.freezeFrame==nil,clip.title==nil,clip.graphic==nil,
              let asset=document.assets.first(where:{$0.id==clip.assetID}),asset.kind != .image else{throw DerivedMediaError.audioOnly}
        guard clip.linkID==nil,clip.groupID==nil else{throw DerivedMediaError.linked}
        guard !TrackDuplication.isMulticamMember(track,in:document) else{throw DerivedMediaError.multicam}
        guard (clip.effects ?? []).isEmpty,clip.visualAnimation==nil,(clip.propertyAnimations ?? []).isEmpty,
              !(document.sequence.transitions ?? []).contains(where:{$0.leftClipID==clipID || $0.rightClipID==clipID}) else{throw DerivedMediaError.styled}
        guard !document.sequence.markers.contains(where:{$0.clipID==clipID}) else{throw DerivedMediaError.sourceMarkers}
        var result:DerivedMediaRecipe
        if let previous=asset.derivation {
            guard clip.sourceStart == .zero,clip.duration==asset.duration else{throw DerivedMediaError.trimmedDerivative}
            result=previous;result.operation=operation
        }else{result = .init(sourceAssetID:asset.id,sourceStart:clip.sourceStart,sourceDuration:clip.duration,operation:operation)}
        guard let source=document.assets.first(where:{$0.id==result.sourceAssetID}) else{throw DerivedMediaError.invalidOperation}
        try result.validate(source:source)
        return result
    }
    public static func replacing(clipID:UUID,with prepared:MediaAsset,in document:ProjectDocument)throws->ProjectDocument {
        guard let recipe=prepared.derivation else{throw DerivedMediaError.invalidOperation}
        let expected=try self.recipe(clipID:clipID,operation:recipe.operation,in:document)
        guard recipe==expected,prepared.duration==recipe.outputDuration,prepared.preparedURL != nil,
              !document.assets.contains(where:{$0.id==prepared.id}) else{throw DerivedMediaError.invalidOperation}
        var next=document
        next.assets.append(prepared)
        for t in next.sequence.tracks.indices {
            if let c=next.sequence.tracks[t].clips.firstIndex(where:{$0.id==clipID}) {
                next.sequence.tracks[t].clips[c].assetID=prepared.id
                next.sequence.tracks[t].clips[c].sourceStart = .zero
                next.sequence.tracks[t].clips[c].duration=prepared.duration
                next.sequence.tracks[t].clips[c].speed=1
                // Existing timeline envelopes and DSP settings stay at their exact edit clocks.
            }
        }
        try next.validate()
        return next
    }
    public static func validate(in document:ProjectDocument)throws {
        for asset in document.assets {
            guard let recipe=asset.derivation else{continue}
            guard let prepared=asset.preparedURL,prepared != asset.url,
                  prepared.isFileURL || prepared.scheme==nil,
                  let source=document.assets.first(where:{$0.id==recipe.sourceAssetID}),
                  asset.kind == .audio,asset.url==source.url,asset.duration==recipe.outputDuration else{throw DerivedMediaError.missingPreparation}
            try recipe.validate(source:source)
        }
    }
}
