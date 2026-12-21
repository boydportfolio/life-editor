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
    /// Continuous inverse of the ramp integral, evaluated on the same sample clock.
    func outputPosition(sourcePosition:Double,sourceFrames:Int64,outputFrames:Int64)->Double {
        switch self {
        case .reverse:return Double(sourceFrames)-sourcePosition
        case .speedRamp(let start,let end):
            let integral=sourcePosition/Double(sourceFrames)*(start+end)/2
            let discriminant=max(0,start*start+2*(end-start)*integral)
            return Double(outputFrames)*2*integral/(start+sqrt(discriminant))
        }
    }
    /// Source sample position for an output sample; integral of the continuously varying rate.
    public func sourcePosition(outputFrame:Int64,sourceFrames:Int64,outputFrames:Int64)->Double {
        sourcePosition(outputPosition:Double(outputFrame),sourceFrames:sourceFrames,outputFrames:outputFrames)
    }
    /// Video frame clocks need not fall on an integer 48 kHz sample. Keep the
    /// continuous position until choosing an actual source presentation timestamp.
    public func sourcePosition(outputPosition:Double,sourceFrames:Int64,outputFrames:Int64)->Double {
        switch self {
        case .reverse:return Double(sourceFrames-1)-outputPosition
        case .speedRamp(let start,let end):
            let u=outputPosition/Double(max(1,outputFrames))
            return Double(sourceFrames)*(start*u+(end-start)*u*u/2)/((start+end)/2)
        }
    }
}

/// Prepared full-quality media is required, not a disposable preview. The original asset
/// remains registered so rates can be edited again without repeatedly resampling.
public struct DerivedMediaRecipe: Codable, Equatable, Sendable {
    public var sourceAssetID:UUID
    public var sourceStart:RationalTime
    public var sourceDuration:RationalTime
    public var operation:AudioRetimingOperation
    /// Nil denotes legacy audio preparation. Video uses this explicit output clock.
    public var videoFrameRate:FrameRate?
    /// Optional for lossless legacy decode; ramps default to varispeed.
    public var preservesPitch:Bool?
    public var outputKind:AssetKind {videoFrameRate == nil ? .audio:.video}
    public init(sourceAssetID:UUID,sourceStart:RationalTime,sourceDuration:RationalTime,operation:AudioRetimingOperation,
                videoFrameRate:FrameRate? = nil,preservesPitch:Bool? = nil) {
        self.sourceAssetID=sourceAssetID;self.sourceStart=sourceStart;self.sourceDuration=sourceDuration;self.operation=operation
        self.videoFrameRate=videoFrameRate;self.preservesPitch=preservesPitch
    }
    public var sourceFrameCount:Int64 {Int64((sourceDuration.seconds*48000).rounded())}
    public var outputDuration:RationalTime? {
        guard sourceDuration.seconds.isFinite,sourceDuration.seconds>0,sourceDuration.seconds<=3600,
              let count=try? operation.outputFrameCount(sourceFrames:sourceFrameCount),count>0 else{return nil}
        return .init(value:count,timescale:48000)
    }
    public func validate(source:MediaAsset)throws {
        if case .reverse=operation,preservesPitch == true {throw DerivedMediaError.invalidOperation}
        if let rate=videoFrameRate {
            guard source.kind == .video,rate.numerator>0,rate.denominator>0,
                  rate.numerator<=1_000_000,rate.denominator<=1_000_000,
                  (1...120).contains(Double(rate.numerator)/Double(rate.denominator)) else{throw DerivedMediaError.invalidOperation}
        }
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
        case .audioOnly:return "Select an ordinary audio or video clip at 1× speed."
        case .linked:return "Reverse and speed ramps require an ungrouped clip or a linked picture and audio pair with matching source ranges."
        case .multicam:return "Prepare reverse and speed ramps outside multicam groups."
        case .styled:return "Remove effects, motion and transitions before preparing this media. Volume, fades and audio settings are preserved."
        case .sourceMarkers:return "Move source markers inside the selected source range before preparing this edit."
        case .trimmedDerivative:return "Use the complete prepared clip to edit its reverse or speed-ramp settings. Undo its trim or split first."
        case .invalidOperation:return "Choose rates from 0.25× to 4× and a source window no longer than one hour."
        case .missingPreparation:return "This edit requires its prepared media. Relink its WAV or MOV, or regenerate it from the original recording."
        case .stale:return "The project changed. Prepare this edit again."
        }
    }
}

public enum DerivedMediaEditing {
    public static func recipe(clipID:UUID,operation:AudioRetimingOperation,preservesPitch:Bool? = nil,in document:ProjectDocument)throws->DerivedMediaRecipe {
        try document.validate()
        guard let track=document.sequence.tracks.first(where:{$0.clips.contains(where:{$0.id==clipID})}),
              let clip=track.clips.first(where:{$0.id==clipID}) else{throw DocumentError.clipNotFound}
        guard !track.isLocked else{throw DocumentError.lockedTrack}
        guard (track.kind == .audio || track.kind == .video),clip.speed==1,clip.freezeFrame==nil,clip.title==nil,clip.graphic==nil,
              let asset=document.assets.first(where:{$0.id==clip.assetID}),asset.kind != .image,
              track.kind == .audio || asset.kind == .video else{throw DerivedMediaError.audioOnly}
        let members=try members(for:clip,in:document)
        let video=members.contains{$0.track.kind == .video}
        for member in members {
            let edited=member.clip
            guard !member.track.isLocked else{throw DocumentError.lockedTrack}
            guard !TrackDuplication.isMulticamMember(member.track,in:document) else{throw DerivedMediaError.multicam}
            guard (edited.effects ?? []).isEmpty,edited.visualAnimation==nil,(edited.propertyAnimations ?? []).isEmpty,
                  !(document.sequence.transitions ?? []).contains(where:{$0.leftClipID==edited.id || $0.rightClipID==edited.id}) else{throw DerivedMediaError.styled}
            let clipEnd=try edited.sourceStart.checkedAdding(edited.duration)
            for marker in document.sequence.markers where marker.clipID==edited.id {
                guard marker.time>=edited.sourceStart,marker.time<clipEnd,
                      try marker.time.checkedAdding(marker.duration)<=clipEnd else{throw DerivedMediaError.sourceMarkers}
            }
        }
        var result:DerivedMediaRecipe
        if let previous=asset.derivation {
            guard clip.sourceStart == .zero,clip.duration==asset.duration else{throw DerivedMediaError.trimmedDerivative}
            result=previous;result.operation=operation
        }else{result = .init(sourceAssetID:asset.id,sourceStart:clip.sourceStart,sourceDuration:clip.duration,operation:operation,videoFrameRate:video ? document.sequence.settings.frameRate:nil)}
        result.videoFrameRate=video ? (result.videoFrameRate ?? document.sequence.settings.frameRate):nil
        result.preservesPitch=preservesPitch
        guard let source=document.assets.first(where:{$0.id==result.sourceAssetID}) else{throw DerivedMediaError.invalidOperation}
        try result.validate(source:source)
        return result
    }
    public static func replacing(clipID:UUID,with prepared:MediaAsset,in document:ProjectDocument)throws->ProjectDocument {
        guard let recipe=prepared.derivation else{throw DerivedMediaError.invalidOperation}
        let expected=try self.recipe(clipID:clipID,operation:recipe.operation,preservesPitch:recipe.preservesPitch,in:document)
        guard recipe==expected,prepared.kind==recipe.outputKind,prepared.duration==recipe.outputDuration,prepared.preparedURL != nil,
              !document.assets.contains(where:{$0.id==prepared.id}) else{throw DerivedMediaError.invalidOperation}
        guard let original=document.sequence.tracks.lazy.flatMap(\.clips).first(where:{$0.id==clipID}) else{throw DocumentError.clipNotFound}
        let memberIDs=Set(try members(for:original,in:document).map{$0.clip.id})
        var next=document
        next.assets.append(prepared)
        for t in next.sequence.tracks.indices {
            for c in next.sequence.tracks[t].clips.indices where memberIDs.contains(next.sequence.tracks[t].clips[c].id) {
                var clip=next.sequence.tracks[t].clips[c]
                let oldFrames=Int64((clip.duration.seconds*48000).rounded())
                let newFrames=Int64((prepared.duration.seconds*48000).rounded())
                clip.volume=try clip.volume.retimed(by:newFrames,over:oldFrames)
                clip.loopFade=try clip.loopFade?.retimed(by:newFrames,over:oldFrames)
                clip.opacity=try clip.opacity.retimed(by:newFrames,over:oldFrames)
                let previous=document.assets.first(where:{$0.id==clip.assetID})?.derivation
                for index in next.sequence.markers.indices where next.sequence.markers[index].clipID==clip.id {
                    let marker=next.sequence.markers[index]
                    let point=marker.duration == .zero
                    let start=try mapMarkerTime(marker.time,clip:clip,previous:previous,recipe:recipe,point:point)
                    let end=try mapMarkerTime(marker.time.checkedAdding(marker.duration),clip:clip,previous:previous,recipe:recipe,point:point)
                    let low=min(start,end),high=max(start,end)
                    next.sequence.markers[index].time=low
                    next.sequence.markers[index].duration=try high.checkedSubtracting(low)
                }
                clip.assetID=prepared.id
                clip.sourceStart = .zero
                clip.duration=prepared.duration
                clip.speed=1
                next.sequence.tracks[t].clips[c]=clip
            }
        }
        try next.validate()
        return next
    }
    private static func members(for selected:Clip,in document:ProjectDocument)throws->[(track:Track,clip:Clip)] {
        let matching=document.sequence.tracks.flatMap { track in
            track.clips.filter { $0.id==selected.id || (selected.linkID != nil && $0.linkID==selected.linkID) }
                .map { (track:track,clip:$0) }
        }
        guard matching.allSatisfy({$0.clip.groupID==nil}) else{throw DerivedMediaError.linked}
        guard selected.linkID != nil else{return matching}
        guard matching.count==2,Set(matching.map{$0.track.kind})==[.video,.audio],
              matching.allSatisfy({_,clip in
                  clip.assetID==selected.assetID && clip.start==selected.start && clip.sourceStart==selected.sourceStart &&
                  clip.duration==selected.duration && clip.speed==1 && clip.freezeFrame==nil
              }) else{throw DerivedMediaError.linked}
        return matching
    }
    private static func mapMarkerTime(_ time:RationalTime,clip:Clip,previous:DerivedMediaRecipe?,
                                      recipe:DerivedMediaRecipe,point:Bool)throws->RationalTime {
        let local=try time.checkedSubtracting(clip.sourceStart).seconds*48000
        let sourceFrames=recipe.sourceFrameCount
        let newFrames=try recipe.operation.outputFrameCount(sourceFrames:sourceFrames)
        let original:Double
        if let previous {
            let oldFrames=try previous.operation.outputFrameCount(sourceFrames:sourceFrames)
            original=previous.operation.sourcePosition(outputPosition:local,sourceFrames:sourceFrames,outputFrames:oldFrames)
                + (previous.operation == .reverse && !point ? 1:0)
        }else{original=local}
        let mapped=recipe.operation.outputPosition(sourcePosition:max(0,min(Double(sourceFrames),original)),
                                                   sourceFrames:sourceFrames,outputFrames:newFrames)
            - (recipe.operation == .reverse && point ? 1:0)
        return .init(value:Int64(max(0,min(Double(newFrames-(point ? 1:0)),mapped.rounded()))),timescale:48000)
    }
    public static func validate(in document:ProjectDocument)throws {
        for asset in document.assets {
            guard let recipe=asset.derivation else{continue}
            guard let prepared=asset.preparedURL,prepared != asset.url,
                  prepared.isFileURL || prepared.scheme==nil,
                  let source=document.assets.first(where:{$0.id==recipe.sourceAssetID}),
                  asset.kind == recipe.outputKind,asset.url==source.url,asset.duration==recipe.outputDuration else{throw DerivedMediaError.missingPreparation}
            try recipe.validate(source:source)
        }
    }
}
