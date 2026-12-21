import Foundation
import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

@MainActor private func retimeVideoFixture(_ root:URL,withAudio:Bool,rotated:Bool=false,alpha:Bool=false)async throws->URL {
    let video=root.appendingPathComponent("Frames.mov")
    let writer=try AVAssetWriter(outputURL:video,fileType:.mov)
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:alpha ? AVVideoCodecType.proRes4444:AVVideoCodecType.proRes422,AVVideoWidthKey:64,AVVideoHeightKey:32])
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
        kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:64,kCVPixelBufferHeightKey as String:32])
    if rotated{input.transform = .init(a:0,b:1,c:-1,d:0,tx:32,ty:0)}
    writer.add(input);try #require(writer.startWriting());writer.startSession(atSourceTime:.zero)
    let context=CIContext()
    for index in 0..<8 {
        while !input.isReadyForMoreMediaData{try await Task.sleep(for:.milliseconds(1))}
        var buffer:CVPixelBuffer?
        try #require(CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&buffer)==kCVReturnSuccess)
        let level=CGFloat(index+1)/10
        context.render(CIImage(color:CIColor(red:level,green:0,blue:1-level,alpha:alpha ? 0.5:1)).cropped(to:.init(x:0,y:0,width:64,height:32)),to:buffer!)
        try #require(adaptor.append(buffer!,withPresentationTime:.init(value:Int64(index),timescale:8)))
    }
    input.markAsFinished();writer.endSession(atSourceTime:.init(value:1,timescale:1));await writer.finishWriting()
    try #require(writer.status == .completed)
    guard withAudio else{return video}
    let wav=root.appendingPathComponent("Samples.wav")
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    do {
        let file=try AVAudioFile(forWriting:wav,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new})
        let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!;buffer.frameLength=48000
        for index in 0..<48000 {let value=Float(index)/48000-0.5;buffer.floatChannelData![0][index]=value;buffer.floatChannelData![1][index] = -value}
        try file.write(from:buffer)
    }
    let composition=AVMutableComposition(),v=AVURLAsset(url:video),a=AVURLAsset(url:wav)
    let vt=composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid)!
    let at=composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)!
    try vt.insertTimeRange(.init(start:.zero,duration:.init(value:1,timescale:1)),of:try await v.loadTracks(withMediaType:.video)[0],at:.zero)
    try at.insertTimeRange(.init(start:.zero,duration:.init(value:1,timescale:1)),of:try await a.loadTracks(withMediaType:.audio)[0],at:.zero)
    let output=root.appendingPathComponent("Original.mov"),session=AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetPassthrough)!
    try await session.export(to:output,as:.mov)
    return output
}

private func retimePixel(_ image:CGImage)->[UInt8] {
    var bytes=[UInt8](repeating:0,count:4)
    let context=CGContext(data:&bytes,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image,in:.init(x:0,y:0,width:1,height:1));return bytes
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingReverseAndRampPreserveDecodedFrameMappingAudioAndExport()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:true),bytes=try Data(contentsOf:url)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let originalGenerator=AVAssetImageGenerator(asset:AVURLAsset(url:url));originalGenerator.requestedTimeToleranceBefore = .zero;originalGenerator.requestedTimeToleranceAfter = .zero
    var sourcePixels:[[UInt8]]=[]
    for index in 0..<8 {sourcePixels.append(retimePixel(try await originalGenerator.image(at:.init(value:Int64(index),timescale:8)).image))}
    for operation in [AudioRetimingOperation.reverse,.speedRamp(startRate:0.5,endRate:1.5)] {
        let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:operation,videoFrameRate:.init(numerator:8))
        let prepared=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent(UUID().uuidString))
        let generator=AVAssetImageGenerator(asset:AVURLAsset(url:prepared.preparedURL!));generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero
        #expect(prepared.kind == .video && prepared.derivation==recipe)
        for index in 0..<8 {
            let position=operation.sourcePosition(outputFrame:Int64(index*6000),sourceFrames:48000,outputFrames:48000)
            let expected=min(7,max(0,Int(floor(position/6000))))
            let pixel=retimePixel(try await generator.image(at:.init(value:Int64(index),timescale:8)).image)
            for channel in [0,2]{#expect(abs(Int(pixel[channel])-Int(sourcePixels[expected][channel]))<4)}
        }
        let movie=AVURLAsset(url:prepared.preparedURL!),tracks=try await movie.loadTracks(withMediaType:.audio)
        #expect(tracks.count==1)
        let reader=try AVAssetReader(asset:movie),output=AVAssetReaderTrackOutput(track:tracks[0],outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:32,AVLinearPCMIsFloatKey:true,AVLinearPCMIsNonInterleaved:false])
        reader.add(output);try #require(reader.startReading());var samples:[Float]=[]
        while let buffer=output.copyNextSampleBuffer(),let block=CMSampleBufferGetDataBuffer(buffer) {
            var values=[Float](repeating:0,count:CMSampleBufferGetNumSamples(buffer)*2)
            let byteCount=values.count*4
            try #require(values.withUnsafeMutableBytes{CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:byteCount,destination:$0.baseAddress!)}==noErr)
            samples += stride(from:0,to:values.count,by:2).map{values[$0]}
        }
        #expect(samples.count==48000)
        for index in [100,12000,30000,47000] {
            let position=operation.sourcePosition(outputFrame:Int64(index),sourceFrames:48000,outputFrames:48000)
            #expect(abs(samples[index]-Float(position/48000-0.5))<0.0002)
        }
        let clip=Clip(assetID:source.id,duration:source.duration)
        let document=ProjectDocument(sequence:.init(settings:.init(width:64,height:32,frameRate:.init(numerator:8)),tracks:[.init(name:"Video",kind:.video,clips:[clip])]),assets:[source])
        let edited=try DerivedMediaEditing.replacing(clipID:clip.id,with:prepared,in:document)
        let package=root.appendingPathComponent(UUID().uuidString+".lifeedit");try ProjectPackage.collect(edited,to:package)
        let reopened=try ProjectPackage.read(from:package),pipeline=MediaPipeline(),snapshot=ProjectSnapshot(document:reopened)
        let preview=try await pipeline.prepare(snapshot),previewGenerator=AVAssetImageGenerator(asset:preview.playerItem.asset);previewGenerator.videoComposition=preview.playerItem.videoComposition
        let exported=root.appendingPathComponent(UUID().uuidString+".mov")
        try await pipeline.export(snapshot,to:exported,options:.init(format:.proRes))
        let exportGenerator=AVAssetImageGenerator(asset:AVURLAsset(url:exported))
        let p=retimePixel(try await previewGenerator.image(at:.init(value:1,timescale:2)).image)
        let e=retimePixel(try await exportGenerator.image(at:.init(value:1,timescale:2)).image)
        for channel in 0..<3{#expect(abs(Int(p[channel])-Int(e[channel]))<12)}
    }
    #expect(try Data(contentsOf:url)==bytes)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingSilentSourceAndCancellationCleanRequiredStages()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-cancel-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:false),bytes=try Data(contentsOf:url)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse,videoFrameRate:.init(numerator:8))
    let required=root.appendingPathComponent("Required")
    var cancelled=false
    do{_ = try await RetimedMedia.prepare(source:source,recipe:recipe,directory:required){value in if value>0.1{withUnsafeCurrentTask{$0?.cancel()}}}}
    catch is CancellationError{cancelled=true}
    let contents=try FileManager.default.contentsOfDirectory(atPath:required.path)
    #expect(cancelled && contents.isEmpty)
    let prepared=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:required)
    #expect(try await AVURLAsset(url:prepared.preparedURL!).loadTracks(withMediaType:.audio).isEmpty)
    #expect(try Data(contentsOf:url)==bytes)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingRationalOutputClockAndOrientationArePreserved()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-clock-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:false,rotated:true)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let rate=FrameRate(numerator:24000,denominator:1001)
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse,videoFrameRate:rate)
    let prepared=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent("Required"))
    let asset=AVURLAsset(url:prepared.preparedURL!),track=try #require(try await asset.loadTracks(withMediaType:.video).first)
    #expect(try await track.load(.naturalSize)==CGSize(width:32,height:64))
    #expect(abs(try await asset.load(.duration).seconds-1)<1.0/48000)
    let descriptions=try await track.load(.formatDescriptions)
    let extensions=try #require(CMFormatDescriptionGetExtensions(descriptions[0])) as NSDictionary
    #expect(extensions[kCMFormatDescriptionExtension_TransferFunction] as? String==AVVideoTransferFunction_IEC_sRGB)
    let reader=try AVAssetReader(asset:asset),output=AVAssetReaderTrackOutput(track:track,outputSettings:nil)
    reader.add(output);try #require(reader.startReading());var times:[CMTime]=[]
    while let sample=output.copyNextSampleBuffer() {if CMSampleBufferGetNumSamples(sample)>0{times.append(CMSampleBufferGetPresentationTimeStamp(sample))}}
    #expect(reader.status == .completed && times.count==24)
    for (first,second) in zip(times,times.dropFirst()) {#expect(CMTimeCompare(CMTimeSubtract(second,first),rate.frameDuration.cmTime)==0)}
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingPreservesTransparentSourceAlpha()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-alpha-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:false,alpha:true)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse,videoFrameRate:.init(numerator:8))
    let result=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent("Required"))
    let original=AVAssetImageGenerator(asset:AVURLAsset(url:url)),prepared=AVAssetImageGenerator(asset:AVURLAsset(url:result.preparedURL!))
    original.requestedTimeToleranceBefore = .zero;original.requestedTimeToleranceAfter = .zero
    prepared.requestedTimeToleranceBefore = .zero;prepared.requestedTimeToleranceAfter = .zero
    let expected=retimePixel(try await original.image(at:.init(value:7,timescale:8)).image)
    let actual=retimePixel(try await prepared.image(at:.zero).image)
    #expect(expected[3]>120 && expected[3]<140)
    for channel in 0..<4 {#expect(abs(Int(expected[channel])-Int(actual[channel]))<4)}
}

private final class PendingVideoRetimingFrameSource:@unchecked Sendable,VideoRetimingFrameSource {
    private let lock=NSLock()
    private var pending:CheckedContinuation<VideoRetimingFrame,any Error>?
    private var cancelled=false
    var isPending:Bool{lock.withLock{pending != nil}}
    var wasCancelled:Bool{lock.withLock{cancelled}}
    func image(at time:CMTime)async throws->VideoRetimingFrame {
        try await withCheckedThrowingContinuation{continuation in
            let alreadyCancelled=lock.withLock{if cancelled{return true};pending=continuation;return false}
            if alreadyCancelled{continuation.resume(throwing:CancellationError())}
        }
    }
    func cancel(){
        let continuation=lock.withLock{cancelled=true;let value=pending;pending=nil;return value}
        continuation?.resume(throwing:CancellationError())
    }
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingCancellationInterruptsPendingAsyncFrameAndCleansStage()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-pending-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:false),original=try Data(contentsOf:url)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse,videoFrameRate:.init(numerator:8))
    let frames=PendingVideoRetimingFrameSource(),required=root.appendingPathComponent("Required")
    let task=Task{@MainActor in try await VideoRetimedMedia.prepare(source:source,recipe:recipe,directory:required,progress:nil,frameSourceFactory:{_ in frames})}
    for _ in 0..<1000 {if frames.isPending{break};try await Task.sleep(for:.milliseconds(1))}
    try #require(frames.isPending)
    let start=ContinuousClock.now;task.cancel()
    do{_ = try await task.value;Issue.record("Pending frame preparation completed after cancellation")}
    catch is CancellationError{}
    #expect(frames.wasCancelled && !frames.isPending)
    #expect(ContinuousClock.now-start < .seconds(1))
    #expect(try FileManager.default.contentsOfDirectory(atPath:required.path).isEmpty)
    #expect(try Data(contentsOf:url)==original)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingCoprimeCustomRateKeepsFrameClockAudioDurationAndRelink()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-coprime-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=try await retimeVideoFixture(root,withAudio:true)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let rate=FrameRate(numerator:59999,denominator:1000)
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.speedRamp(startRate:0.6,endRate:2),videoFrameRate:rate)
    let result=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent("Required"))
    let asset=AVURLAsset(url:result.preparedURL!),actual=try await asset.load(.duration)
    let duration=try #require(recipe.outputDuration)
    #expect(abs(actual.seconds-duration.seconds)<=1.0/48000)
    let video=try #require(try await asset.loadTracks(withMediaType:.video).first)
    let reader=try AVAssetReader(asset:asset),output=AVAssetReaderTrackOutput(track:video,outputSettings:nil)
    reader.add(output);try #require(reader.startReading());var times:[CMTime]=[]
    while let sample=output.copyNextSampleBuffer(){if CMSampleBufferGetNumSamples(sample)>0{times.append(CMSampleBufferGetPresentationTimeStamp(sample))}}
    #expect(reader.status == .completed && times.count==47)
    for (first,second) in zip(times,times.dropFirst()){#expect(CMTimeCompare(CMTimeSubtract(second,first),rate.frameDuration.cmTime)==0)}
    let audio=try #require(try await asset.loadTracks(withMediaType:.audio).first)
    let audioReader=try AVAssetReader(asset:asset),pcm=AVAssetReaderTrackOutput(track:audio,outputSettings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:32,AVLinearPCMIsFloatKey:true,AVLinearPCMIsNonInterleaved:false])
    audioReader.add(pcm);try #require(audioReader.startReading());var count=0
    while let sample=pcm.copyNextSampleBuffer(){count+=CMSampleBufferGetNumSamples(sample)}
    #expect(audioReader.status == .completed && count==36923)
    let clip=Clip(assetID:source.id,duration:source.duration)
    let document=ProjectDocument(sequence:.init(settings:.init(frameRate:rate),tracks:[.init(name:"Video",kind:.video,clips:[clip])]),assets:[source])
    let edited=try DerivedMediaEditing.replacing(clipID:clip.id,with:result,in:document)
    let relinked=try ProjectPackage.relinkingPrepared(edited,assetID:result.id,to:result.preparedURL!,kind:.video,duration:.init(value:actual.value,timescale:Int64(actual.timescale)))
    #expect(relinked==edited)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func videoRetimingExplicitFirstTrackMatchesPipelineWhenDisabled()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-retime-first-track-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("Multiple.mov"),writer=try AVAssetWriter(outputURL:url,fileType:.mov)
    let settings:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.proRes4444,AVVideoWidthKey:32,AVVideoHeightKey:32]
    let inputs=[AVAssetWriterInput(mediaType:.video,outputSettings:settings),AVAssetWriterInput(mediaType:.video,outputSettings:settings)]
    inputs[0].marksOutputTrackAsEnabled=false
    let adaptors=inputs.map{AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:$0,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:32,kCVPixelBufferHeightKey as String:32])}
    for input in inputs{writer.add(input)}
    try #require(writer.startWriting());writer.startSession(atSourceTime:.zero)
    let context=CIContext()
    for frame in 0..<4 {
        for index in 0..<2 {
            while !inputs[index].isReadyForMoreMediaData{try await Task.sleep(for:.milliseconds(1))}
            var buffer:CVPixelBuffer?;try #require(CVPixelBufferPoolCreatePixelBuffer(nil,adaptors[index].pixelBufferPool!,&buffer)==kCVReturnSuccess)
            let color=index==0 ? CIColor(red:1,green:0,blue:0):CIColor(red:0,green:0,blue:1)
            context.render(CIImage(color:color).cropped(to:.init(x:0,y:0,width:32,height:32)),to:buffer!)
            try #require(adaptors[index].append(buffer!,withPresentationTime:.init(value:Int64(frame),timescale:8)))
        }
    }
    for input in inputs{input.markAsFinished()};writer.endSession(atSourceTime:.init(value:1,timescale:2));await writer.finishWriting()
    try #require(writer.status == .completed)
    let original=AVURLAsset(url:url),tracks=try await original.loadTracks(withMediaType:.video)
    try #require(tracks.count==2)
    #expect(try await tracks[0].load(.isEnabled)==false)
    #expect(try await tracks[1].load(.isEnabled)==true)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:2))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse,videoFrameRate:.init(numerator:8))
    let result=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent("Required"))
    let generator=AVAssetImageGenerator(asset:AVURLAsset(url:result.preparedURL!))
    let actual=retimePixel(try await generator.image(at:.zero).image)
    #expect(actual[0]>230 && actual[2]<10)
    let clip=Clip(assetID:source.id,duration:source.duration)
    let document=ProjectDocument(sequence:.init(settings:.init(width:32,height:32,frameRate:.init(numerator:8)),tracks:[.init(name:"First",kind:.video,clips:[clip])]),assets:[source])
    let prepared=try await MediaPipeline().prepare(.init(document:document))
    let preview=AVAssetImageGenerator(asset:prepared.playerItem.asset);preview.videoComposition=prepared.playerItem.videoComposition
    let expected=retimePixel(try await preview.image(at:.zero).image)
    // Identify the selected track by primary dominance; the shared preview's
    // existing SDR transfer conversion may lift a small opposing component.
    #expect(Int(expected[0])>Int(expected[2])+150)
}
