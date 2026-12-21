import Foundation
@preconcurrency import AVFoundation
import CoreGraphics
import CoreImage
import LifeCore

/// Required alpha-capable ProRes/PCM media, sampled on an explicit rational output clock.
/// Only one decoded image and one destination pixel buffer are retained. Reverse
/// decoding seeks the original; it never buffers an entire recording in memory.
@MainActor enum VideoRetimedMedia {
    static func prepare(source:MediaAsset,recipe:DerivedMediaRecipe,directory:URL,
                        progress:(@MainActor @Sendable (Double)->Void)?,
                        frameSourceFactory:((AVAsset)->any VideoRetimingFrameSource)? = nil)async throws->MediaAsset {
        try recipe.validate(source:source)
        guard let rate=recipe.videoFrameRate,let duration=recipe.outputDuration else{throw DerivedMediaError.invalidOperation}
        let staging=directory.appendingPathComponent(".video-retiming-"+UUID().uuidString,isDirectory:true)
        let final=directory.appendingPathComponent("life-retimed-"+UUID().uuidString+".mov")
        try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:true)
        var committed=false
        defer {try? FileManager.default.removeItem(at:staging);if !committed{try? FileManager.default.removeItem(at:final)}}
        let asset=AVURLAsset(url:source.preparedURL ?? source.url)
        guard let track=try await asset.loadTracks(withMediaType:.video).first else{throw DerivedMediaError.audioOnly}
        let natural=try await track.load(.naturalSize),transform=try await track.load(.preferredTransform)
        let bounds=CGRect(origin:.zero,size:natural).applying(transform).standardized
        guard bounds.width.isFinite,bounds.height.isFinite,bounds.width>0,bounds.height>0,
              bounds.width<=8192,bounds.height<=8192,bounds.width*bounds.height<=33_554_432 else{throw MediaError.invalidRange("Video retiming dimensions")}
        let width=Int(bounds.width.rounded()),height=Int(bounds.height.rounded())
        guard width>0,height>0,width<=8192,height<=8192,width*height<=33_554_432 else{throw MediaError.invalidRange("Video retiming dimensions")}
        let picture=staging.appendingPathComponent("picture.mov")
        let timestamps=try await sourceTimestamps(asset:asset,track:track,start:recipe.sourceStart,end:try recipe.sourceStart.checkedAdding(recipe.sourceDuration))
        // Match MediaPipeline's explicit first-track choice, even when that
        // original track is disabled and another track is enabled by default.
        let selected=try await selectedVideoAsset(track:track,transform:transform)
        let frames=frameSourceFactory?(selected) ?? NativeVideoRetimingFrameSource(asset:selected)
        let io=try VideoRetimeIO(frames:frames,url:picture,width:width,height:height,clock:CMTimeScale(rate.numerator))
        try await withTaskCancellationHandler {
            do {
                try await io.start()
                let numerator=duration.value.multipliedReportingOverflow(by:rate.numerator)
                let denominator=duration.timescale.multipliedReportingOverflow(by:rate.denominator)
                guard !numerator.overflow,!denominator.overflow else{throw DerivedMediaError.invalidOperation}
                let count=numerator.partialValue/denominator.partialValue+(numerator.partialValue%denominator.partialValue == 0 ? 0:1)
                guard count>0,count<=1_728_000 else{throw DerivedMediaError.invalidOperation}
                let sourceFrames=recipe.sourceFrameCount,outputFrames=Int64((duration.seconds*48000).rounded())
                for index in 0..<count {
                    try Task.checkCancellation()
                    let at=try rate.frameDuration.checkedScaled(by:index)
                    var lower=0,upper=timestamps.count
                    if case .reverse=recipe.operation {
                        let sourceBoundary=try recipe.sourceStart.checkedAdding(recipe.sourceDuration).checkedSubtracting(at)
                        while lower<upper {
                            let middle=(lower+upper)/2
                            if timestamps[middle]<sourceBoundary {lower=middle+1}else{upper=middle}
                        }
                    }else{
                        let position=recipe.operation.sourcePosition(outputPosition:at.seconds*48000,sourceFrames:sourceFrames,outputFrames:outputFrames)
                        let sourceSeconds=recipe.sourceStart.seconds+max(0,position)/48000
                        // Absorb only floating-point evaluation at rational boundaries.
                        while lower<upper {
                            let middle=(lower+upper)/2
                            if timestamps[middle].seconds<=sourceSeconds+1e-10 {lower=middle+1}else{upper=middle}
                        }
                    }
                    let actual=lower>0 ? timestamps[lower-1]:nil
                    try await io.append(sourceTime:actual,presentation:at)
                    await progress?(0.7*Double(index+1)/Double(count))
                }
                try await io.finish(at:duration)
            }catch{await io.cancelAndWait();throw error}
        } onCancel:{io.cancel()}
        try Task.checkCancellation()
        let tracks=try await asset.loadTracks(withMediaType:.audio)
        if tracks.isEmpty {
            try FileManager.default.moveItem(at:picture,to:final)
        }else{
            var audioRecipe=recipe;audioRecipe.videoFrameRate=nil
            let audio=try await RetimedMedia.prepare(source:source,recipe:audioRecipe,directory:staging){value in progress?(0.7+0.25*value)}
            guard let audioURL=audio.preparedURL else{throw DerivedMediaError.missingPreparation}
            try await mux(video:picture,audio:audioURL,duration:duration,to:final)
        }
        try Task.checkCancellation()
        await progress?(1)
        try Task.checkCancellation()
        let result=MediaAsset(url:source.url,kind:.video,duration:duration,preparedURL:final,derivation:recipe)
        committed=true
        return result
    }
    private static func sourceTimestamps(asset:AVAsset,track:AVAssetTrack,start:RationalTime,end:RationalTime)async throws->[RationalTime] {
        let reader=try AVAssetReader(asset:asset),output=AVAssetReaderTrackOutput(track:track,outputSettings:nil)
        guard reader.canAdd(output) else{throw MediaError.exportUnavailable};reader.add(output)
        reader.timeRange=CMTimeRange(start:.zero,duration:try NativeCompositionClock.time(end,scale:600_000_000))
        let io=BlockingAssetReader(reader:reader,output:output,label:"life.retiming.video.timestamps")
        return try await withTaskCancellationHandler {
            do {
                try await io.start()
                var times:[RationalTime]=[],before:RationalTime?
                var scanned=0
                while let sample=try await io.next().buffer {
                    try Task.checkCancellation()
                    let count=CMSampleBufferGetNumSamples(sample)
                    scanned+=count
                    guard times.count+count<=2_000_000,scanned<=12_000_000 else{throw MediaError.invalidSettings("Video retiming supports up to two million frames in the source window and twelve million before its end.")}
                    for index in 0..<count {
                        var timing=CMSampleTimingInfo()
                        guard CMSampleBufferGetSampleTimingInfo(sample,at:index,timingInfoOut:&timing)==noErr else{throw MediaError.exportUnavailable}
                        let time=timing.presentationTimeStamp
                        if time.isNumeric,time >= .zero {
                            let timestamp=RationalTime(value:time.value,timescale:Int64(time.timescale))
                            if timestamp<start {if before.map({timestamp>$0}) ?? true {before=timestamp}}
                            else if timestamp<end {times.append(timestamp)}
                        }
                    }
                }
                try await io.requireCompleted();await io.cancelAndWait()
                if let before{times.append(before)}
                return Array(Set(times)).sorted()
            }catch{await io.cancelAndWait();throw error}
        }onCancel:{io.cancel()}
    }
    private static func selectedVideoAsset(track:AVAssetTrack,transform:CGAffineTransform)async throws->AVComposition {
        let range=try await track.load(.timeRange)
        let start=CMTimeMaximum(.zero,range.start),end=CMTimeRangeGetEnd(range)
        guard start.isNumeric,end.isNumeric,end>start else{throw MediaError.exportUnavailable}
        let composition=AVMutableComposition()
        guard let selected=composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid) else{throw MediaError.exportUnavailable}
        selected.isEnabled=true;selected.preferredTransform=transform
        try selected.insertTimeRange(CMTimeRange(start:start,end:end),of:track,at:start)
        guard let immutable=composition.copy() as? AVComposition else{throw MediaError.exportUnavailable}
        return immutable
    }
    private static func mux(video:URL,audio:URL,duration:RationalTime,to output:URL)async throws {
        let composition=AVMutableComposition(),picture=AVURLAsset(url:video),sound=AVURLAsset(url:audio)
        guard let v=try await picture.loadTracks(withMediaType:.video).first,
              let a=try await sound.loadTracks(withMediaType:.audio).first,
              let vt=composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid),
              let at=composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid) else{throw MediaError.exportUnavailable}
        try vt.insertTimeRange(.init(start:.zero,duration:duration.cmTime),of:v,at:.zero)
        try at.insertTimeRange(.init(start:.zero,duration:duration.cmTime),of:a,at:.zero)
        guard let session=AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetPassthrough) else{throw MediaError.exportUnavailable}
        let holder=RetimeMuxSession(session)
        try await withTaskCancellationHandler {
            try await session.export(to:output,as:.mov)
            try Task.checkCancellation()
        }onCancel:{holder.session.cancelExport()}
    }
}

private final class RetimeMuxSession:@unchecked Sendable {
    let session:AVAssetExportSession
    init(_ session:AVAssetExportSession){self.session=session}
}

/// An immutable decoded image may cross the async decoder/writer boundary.
struct VideoRetimingFrame:@unchecked Sendable {let image:CGImage}

protocol VideoRetimingFrameSource:Sendable {
    func image(at time:CMTime)async throws->VideoRetimingFrame
    func cancel()
}

private final class NativeVideoRetimingFrameSource:@unchecked Sendable,VideoRetimingFrameSource {
    private let generator:AVAssetImageGenerator
    init(asset:AVAsset) {
        generator=AVAssetImageGenerator(asset:asset)
        generator.appliesPreferredTrackTransform=true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
    }
    func image(at time:CMTime)async throws->VideoRetimingFrame {
        try await withTaskCancellationHandler {
            do {
                try Task.checkCancellation()
                let result=try await generator.image(at:time)
                try Task.checkCancellation()
                return VideoRetimingFrame(image:result.image)
            }catch{if Task.isCancelled{throw CancellationError()};throw error}
        }onCancel:{cancel()}
    }
    func cancel(){generator.cancelAllCGImageGeneration()}
}

/// Only native writer calls run on the dispatch worker. Image generation stays
/// asynchronous so cancellation can interrupt a pending decode immediately.
private final class VideoRetimeIO:@unchecked Sendable {
    private let worker=BlockingIOWorker(label:"life.retiming.video")
    private let lock=NSLock()
    private var cancelled=false
    private let frames:any VideoRetimingFrameSource
    private let writer:AVAssetWriter
    private let input:AVAssetWriterInput
    private let adaptor:AVAssetWriterInputPixelBufferAdaptor
    private let width:Int,height:Int
    // Match both pixel and codec transfer tags. ICC Rec.709 rendering paired
    // with the encoder's Rec.709 transfer can brighten decoded midtones;
    // explicit sRGB preserves appearance across SD/HD source color profiles.
    private let colorSpace=CGColorSpace(name:CGColorSpace.sRGB)!
    private let context=CIContext(options:[.workingColorSpace:CGColorSpace(name:CGColorSpace.linearSRGB)!,
        .outputColorSpace:CGColorSpace(name:CGColorSpace.sRGB)!, .cacheIntermediates:false,.outputPremultiplied:false])
    init(frames:any VideoRetimingFrameSource,url:URL,width:Int,height:Int,clock:CMTimeScale)throws {
        self.width=width;self.height=height;self.frames=frames
        writer=try AVAssetWriter(outputURL:url,fileType:.mov)
        writer.movieTimeScale=48000
        let settings:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.proRes4444,
            AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey:AVVideoTransferFunction_IEC_sRGB,
                AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2]]
        guard writer.canApply(outputSettings:settings,forMediaType:.video) else{throw MediaError.exportUnavailable}
        input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
        input.mediaTimeScale=clock;input.expectsMediaDataInRealTime=false
        adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
        guard writer.canAdd(input) else{throw MediaError.exportUnavailable}
        writer.add(input)
    }
    private func check()throws {if lock.withLock({cancelled}){throw CancellationError()}}
    func start()async throws {
        try await worker.run{[self] in try check();guard writer.startWriting() else{throw writer.error ?? MediaError.exportUnavailable};writer.startSession(atSourceTime:.zero)}
    }
    func append(sourceTime:RationalTime?,presentation:RationalTime)async throws {
        while true {
            let ready=try await worker.run{[self] in try check();guard writer.status == .writing else{throw writer.error ?? MediaError.exportUnavailable};return input.isReadyForMoreMediaData}
            if ready{break};try await Task.sleep(for:.milliseconds(2))
        }
        let image:VideoRetimingFrame?
        if let sourceTime{image=try await frames.image(at:sourceTime.cmTime)}else{image=nil}
        try check()
        try await worker.run{[self] in
            try check()
            guard let pool=adaptor.pixelBufferPool else{throw MediaError.exportUnavailable}
            var buffer:CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault,pool,&buffer)==kCVReturnSuccess,let buffer else{throw MediaError.exportUnavailable}
            CVBufferSetAttachment(buffer,kCVImageBufferAlphaChannelModeKey,kCVImageBufferAlphaChannelMode_StraightAlpha,.shouldPropagate)
            CVBufferSetAttachment(buffer,kCVImageBufferCGColorSpaceKey,colorSpace,.shouldPropagate)
            CVBufferSetAttachment(buffer,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,.shouldPropagate)
            CVBufferSetAttachment(buffer,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_sRGB,.shouldPropagate)
            CVBufferSetAttachment(buffer,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,.shouldPropagate)
            let frame=image.map{CIImage(cgImage:$0.image)} ?? CIImage(color:.clear).cropped(to:CGRect(x:0,y:0,width:width,height:height))
            context.render(frame,to:buffer,bounds:CGRect(x:0,y:0,width:width,height:height),colorSpace:colorSpace)
            try check()
            guard adaptor.append(buffer,withPresentationTime:presentation.cmTime) else{throw writer.error ?? MediaError.exportUnavailable}
        }
    }
    func finish(at duration:RationalTime)async throws {
        try await worker.run{[self] in try check();input.markAsFinished();writer.endSession(atSourceTime:duration.cmTime)}
        await writer.finishWriting()
        try check();guard writer.status == .completed else{throw writer.error ?? MediaError.exportUnavailable}
    }
    func cancel(){lock.withLock{cancelled=true};frames.cancel();worker.enqueue{[self] in writer.cancelWriting()}}
    func cancelAndWait()async {cancel();await worker.fence()}
}
