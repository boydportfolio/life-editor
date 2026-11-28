import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

private func retimingInput(_ url:URL,frames:Int)throws->[Float] {
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    var file:AVAudioFile?=try AVAudioFile(forWriting:url,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new})
    let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(frames))!
    buffer.frameLength=AVAudioFrameCount(frames)
    let values=(0..<frames).map{Float($0)/Float(frames)-0.5}
    for frame in 0..<frames{buffer.floatChannelData![0][frame]=values[frame];buffer.floatChannelData![1][frame] = -values[frame]}
    try file!.write(from:buffer);file=nil
    return values
}
private func retimingSamples(_ url:URL)throws->([Float],[Float]) {
    let file=try AVAudioFile(forReading:url)
    let buffer=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:AVAudioFrameCount(file.length))!
    try file.read(into:buffer)
    return (Array(UnsafeBufferPointer(start:buffer.floatChannelData![0],count:Int(buffer.frameLength))),Array(UnsafeBufferPointer(start:buffer.floatChannelData![1],count:Int(buffer.frameLength))))
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func retimedMediaReversesExactWindowAndRampsContinuously()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-retiming-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("Original.wav"),values=try retimingInput(url,frames:4800)
    let originalBytes=try Data(contentsOf:url)
    let source=MediaAsset(url:url,kind:.audio,duration:.init(value:4800,timescale:48000))
    let reverse=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.init(value:480,timescale:48000),sourceDuration:.init(value:2400,timescale:48000),operation:.reverse)
    let result=try await RetimedMedia.prepare(source:source,recipe:reverse,directory:root.appendingPathComponent("Required"))
    let samples=try retimingSamples(#require(result.preparedURL))
    #expect(samples.0.count==2400 && samples.1.count==2400)
    for index in [0,1,317,1200,2399]{#expect(abs(samples.0[index]-values[2879-index])<0.00001);#expect(abs(samples.1[index]+values[2879-index])<0.00001)}
    #expect(result.url==url && result.derivation==reverse && result.duration==reverse.sourceDuration)
    let ramp=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:reverse.sourceStart,sourceDuration:reverse.sourceDuration,operation:.speedRamp(startRate:0.5,endRate:2))
    let ramped=try await RetimedMedia.prepare(source:source,recipe:ramp,directory:root.appendingPathComponent("Required"))
    let rampSamples=try retimingSamples(#require(ramped.preparedURL))
    #expect(rampSamples.0.count==1920 && ramped.duration == .init(value:1920,timescale:48000))
    for index in [32,400,900,1500,1850]{
        let position=ramp.operation.sourcePosition(outputFrame:Int64(index),sourceFrames:2400,outputFrames:1920)
        let expected=Float((480+position)/4800-0.5)
        #expect(abs(rampSamples.0[index]-expected)<0.0002)
        #expect(abs(rampSamples.0[index]+rampSamples.1[index])<0.00001)
    }
    #expect(try Data(contentsOf:url)==originalBytes)
    let clip=Clip(assetID:source.id,duration:reverse.sourceDuration,sourceStart:reverse.sourceStart)
    let initial=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[clip])]),assets:[source])
    let edited=try DerivedMediaEditing.replacing(clipID:clip.id,with:result,in:initial)
    let saved=root.appendingPathComponent("Portable.lifeedit")
    try ProjectPackage.collect(edited,to:saved)
    let reopened=try ProjectPackage.read(from:saved)
    let normalization=try await MediaPipeline().suggestPeakNormalization(.init(document:reopened),clipID:clip.id,targetDBFS:-6)
    let actualPeak=20*log10(Double(samples.0.map{abs($0)}.max()!))
    #expect(abs(normalization.measuredPeakDBFS-actualPeak)<0.001)
    #expect(normalization.resultingGainDB.isFinite)
    let exported=root.appendingPathComponent("Export.wav")
    try await MediaPipeline().export(.init(document:reopened),to:exported,options:.init(format:.wav))
    let delivered=try retimingSamples(exported)
    #expect(delivered.0.count==2400)
    for index in [50,1000,2300]{#expect(abs(delivered.0[index]-samples.0[index])<0.0001)}
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func retimedMediaCancellationRemovesStagingAndNeverChangesOriginal()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-retiming-cancel-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("Original.wav")
    _ = try retimingInput(url,frames:48000)
    let original=try Data(contentsOf:url),source=MediaAsset(url:url,kind:.audio,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse)
    let required=root.appendingPathComponent("Required")
    var cancelled=false
    do {
        _ = try await RetimedMedia.prepare(source:source,recipe:recipe,directory:required){progress in
            if progress>=0.4{withUnsafeCurrentTask{$0?.cancel()}}
        }
    }catch is CancellationError{cancelled=true}
    #expect(cancelled)
    #expect(try FileManager.default.contentsOfDirectory(atPath:required.path).isEmpty)
    #expect(try Data(contentsOf:url)==original)
}

@Test func retimingSparseTimestampGapHonorsCancellationInsidePCMWorker()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-retiming-gap-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    var asbd=AudioStreamBasicDescription(mSampleRate:48000,mFormatID:kAudioFormatLinearPCM,
        mFormatFlags:kAudioFormatFlagIsFloat|kAudioFormatFlagIsPacked,mBytesPerPacket:8,mFramesPerPacket:1,
        mBytesPerFrame:8,mChannelsPerFrame:2,mBitsPerChannel:32,mReserved:0)
    var description:CMAudioFormatDescription?
    try #require(CMAudioFormatDescriptionCreate(allocator:kCFAllocatorDefault,asbd:&asbd,layoutSize:0,layout:nil,magicCookieSize:0,magicCookie:nil,extensions:nil,formatDescriptionOut:&description)==noErr)
    var block:CMBlockBuffer?
    try #require(CMBlockBufferCreateWithMemoryBlock(allocator:kCFAllocatorDefault,memoryBlock:nil,blockLength:8,blockAllocator:kCFAllocatorDefault,customBlockSource:nil,offsetToData:0,dataLength:8,flags:0,blockBufferOut:&block)==kCMBlockBufferNoErr)
    let data=try #require(block),zeros=[Float](repeating:0,count:2)
    try #require(zeros.withUnsafeBytes{CMBlockBufferReplaceDataBytes(with:$0.baseAddress!,blockBuffer:data,offsetIntoDestination:0,dataLength:8)}==kCMBlockBufferNoErr)
    var timing=CMSampleTimingInfo(duration:CMTime(value:1,timescale:48000),presentationTimeStamp:CMTime(value:1800,timescale:1),decodeTimeStamp:.invalid),sampleSize=8
    var buffer:CMSampleBuffer?
    try #require(CMSampleBufferCreateReady(allocator:kCFAllocatorDefault,dataBuffer:data,formatDescription:description,sampleCount:1,sampleTimingEntryCount:1,sampleTimingArray:&timing,sampleSizeEntryCount:1,sampleSizeArray:&sampleSize,sampleBufferOut:&buffer)==noErr)
    let sample=ReaderSample(buffer:try #require(buffer)),spool=root.appendingPathComponent("source.wav")
    let files=RetimingPCMFiles(spool:spool,output:root.appendingPathComponent("output.wav"))
    try await files.beginSpool()
    let started=ContinuousClock.now
    let job=Task{try await files.append(sample,sourceStart:0,wanted:3600*48000)}
    try await Task.sleep(for:.milliseconds(5))
    files.cancel()
    var cancelled=false
    do{_ = try await job.value}catch is CancellationError{cancelled=true}
    await files.close()
    #expect(cancelled && ContinuousClock.now-started < .seconds(2))
    let bytes=try spool.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
    #expect(bytes<50_000_000)
}
