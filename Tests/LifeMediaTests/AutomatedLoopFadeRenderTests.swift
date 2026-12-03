import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

private func loopFadeInput(_ url:URL,constant:Float?=nil)throws {
    let format=try #require(AVAudioFormat(standardFormatWithSampleRate:48000,channels:2))
    let buffer=try #require(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:96000));buffer.frameLength=96000
    for frame in 0..<96000 {
        let value=constant ?? Float(0.2*sin(Double(frame)*2 * .pi*400/48000))
        for channel in 0..<2 {buffer.floatChannelData![channel][frame]=value}
    }
    let file=try AVAudioFile(forWriting:url,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new})
    try file.write(from:buffer)
}

private func loopFadeFileSamples(_ url:URL)throws->[Float] {
    let file=try AVAudioFile(forReading:url)
    let buffer=try #require(AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:AVAudioFrameCount(file.length)))
    try file.read(into:buffer)
    return Array(UnsafeBufferPointer(start:try #require(buffer.floatChannelData?[0]),count:Int(buffer.frameLength)))
}

@MainActor private func loopFadePreviewSamples(_ item:AVPlayerItem)async throws->[Float] {
    let asset=item.asset,tracks=try await asset.loadTracks(withMediaType:.audio)
    let wanted=Int((try await asset.load(.duration).seconds*48000).rounded())
    let reader=try AVAssetReader(asset:asset)
    let output=AVAssetReaderAudioMixOutput(audioTracks:tracks,audioSettings:[
        AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,
        AVLinearPCMBitDepthKey:32,AVLinearPCMIsFloatKey:true,AVLinearPCMIsNonInterleaved:false])
    output.audioMix=item.audioMix;reader.add(output);try #require(reader.startReading())
    var values:[Float]=[]
    while let sample=output.copyNextSampleBuffer() {
        let frames=CMSampleBufferGetNumSamples(sample)
        guard frames>0,let block=CMSampleBufferGetDataBuffer(sample) else{continue}
        var data=[Float](repeating:0,count:frames*2)
        let status=data.withUnsafeMutableBytes{CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:frames*8,destination:$0.baseAddress!)}
        try #require(status==noErr)
        let position=max(0,Int((CMSampleBufferGetPresentationTimeStamp(sample).seconds*48000).rounded()))
        if position>values.count {values += [Float](repeating:0,count:position-values.count)}
        let skip=max(0,min(frames,values.count-position))
        if skip<frames {values += stride(from:skip*2,to:data.count,by:2).map{data[$0]}}
    }
    try #require(reader.status == .completed)
    if values.count<wanted {values += [Float](repeating:0,count:wanted-values.count)}
    if values.count>wanted {values.removeLast(values.count-wanted)}
    return values
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func automatedLoopFadeNativeOverlapPreservesCurvesAndMatchesSavedPreviewExport()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-automated-loop-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let sourceURL=root.appendingPathComponent("Original.wav");try loopFadeInput(sourceURL)
    let bytes=try Data(contentsOf:sourceURL),pipeline=MediaPipeline()
    let asset=try await pipeline.probe(sourceURL).asset
    let volume=AutomationEnvelope(baseValue:0.8,points:[
        .init(time:.zero,value:0.4),
        .init(time:.init(value:1,timescale:4),value:0.9,interpolation:.eased),
        .init(time:.init(value:1,timescale:2),value:0.3,interpolation:.hold),
        .init(time:.init(value:3,timescale:4),value:0.7),
        .init(time:.init(value:5,timescale:4),value:0.4)
    ],evaluationOffset:.init(value:1,timescale:8))
    let clip=Clip(assetID:asset.id,duration:.init(value:1,timescale:1),sourceStart:.init(value:1,timescale:4),volume:volume)
    let original=ProjectDocument(sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"Loop",kind:.audio,clips:[clip])]),assets:[asset])
    for curve in LoopCrossfade.allCases {
        let loop=try AudioLoopEditing.repeating(clipID:clip.id,count:3,crossfade:.init(value:1,timescale:4),curve:curve,in:original)
        let package=root.appendingPathComponent(curve.rawValue+".lifeedit")
        try ProjectPackage.collect(loop,to:package)
        let reopened=try ProjectPackage.read(from:package)
        let passes=reopened.sequence.tracks.flatMap(\.clips)
        #expect(passes.allSatisfy{$0.volume==volume && $0.loopFade != nil})
        let snapshot=ProjectSnapshot(document:reopened),prepared=try await pipeline.prepare(snapshot)
        let preview=try await loopFadePreviewSamples(prepared.playerItem)
        let output=root.appendingPathComponent(curve.rawValue+".wav")
        try await pipeline.export(snapshot,to:output,options:.init(format:.wav))
        let delivered=try loopFadeFileSamples(output)
        #expect(delivered.count==120000 && preview.count==delivered.count)
        var difference=0.0,referenceError=0.0,worstFrame=0,worstExpected=0.0
        // Check midpoints across incoming/outgoing overlaps and all three authored
        // interpolation modes, avoiding one-sample discontinuity boundaries.
        for frame in stride(from:101,to:delivered.count-101,by:113) {
            let time=RationalTime(value:Int64(frame),timescale:48000)
            let gain=passes.filter{$0.start<=time && time<$0.end}.reduce(0.0){sum,pass in
                let local=time-pass.start
                return sum+pass.volume.value(at:local)*(pass.loopFade?.value(at:local) ?? 1)
            }
            let expected=0.2*sin(Double(frame)*2 * .pi*400/48000)*gain
            difference=max(difference,abs(Double(delivered[frame]-preview[frame])))
            if abs(Double(delivered[frame])-expected)>referenceError {referenceError=abs(Double(delivered[frame])-expected);worstFrame=frame;worstExpected=expected}
        }
        #expect(difference<0.0001)
        #expect(referenceError<0.002,"worst frame \(worstFrame): actual \(delivered[worstFrame]), expected \(worstExpected)")
        let measured=try await pipeline.measure(snapshot)
        let peak=delivered.map{abs($0)}.max()!
        #expect(abs(measured.peakDBFS-20*log10(Double(peak)))<0.02)
    }
    #expect(try Data(contentsOf:sourceURL)==bytes)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func automatedLoopFadeLimiterUsesCombinedGainOnceAndTrimSplitKeepAudioClock()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-loop-limiter-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("Constant.wav");try loopFadeInput(url,constant:1)
    let asset=MediaAsset(url:url,kind:.audio,duration:.init(value:2,timescale:1))
    let fade=AutomationEnvelope(points:[
        .init(time:.zero,value:0.1,interpolation:.hold),.init(time:.init(value:1,timescale:4),value:0.1),
        .init(time:.init(value:1,timescale:2),value:1),.init(time:.init(value:1,timescale:1),value:1)])
    let limited=Clip(assetID:asset.id,duration:.init(value:1,timescale:1),volume:.init(baseValue:2,points:[.init(time:.zero,value:1)]),audio:.init(limiterEnabled:true,limiterCeilingDB:-6),loopFade:fade)
    let rendered=try await AudioProcessing.prepare(asset:AVURLAsset(url:url),clip:limited)
    #expect(rendered.envelope == .init())
    let limitedSamples=try loopFadeFileSamples(rendered.url)
    #expect(limitedSamples.count==48000)
    #expect(abs(Double(limitedSamples[4800])-0.2)<0.0001)
    #expect(Double(limitedSamples.map{abs($0)}.max()!)<=pow(10,-6.0/20)+0.00001)
    var ordinary=limited;ordinary.volume.baseValue=0.5;ordinary.audio=nil
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[ordinary])]),assets:[asset])
    let pipeline=MediaPipeline(),original=try await pipeline.prepare(.init(document:document))
    let originalSamples=try await loopFadePreviewSamples(original.playerItem)
    let editor=ProjectEditor(document:document)
    try editor.perform(.split(clipID:ordinary.id,at:.init(value:1,timescale:2)))
    let split=try await pipeline.prepare(editor.snapshot)
    let splitSamples=try await loopFadePreviewSamples(split.playerItem)
    #expect(splitSamples.count==originalSamples.count)
    for i in stride(from:100,to:47800,by:97) {#expect(abs(splitSamples[i]-originalSamples[i])<0.00001)}
    editor.undo()
    try editor.perform(.trim(clipID:ordinary.id,start:.init(value:1,timescale:4),end:.init(value:3,timescale:4)))
    let trimmed=try await pipeline.prepare(editor.snapshot)
    let trimSamples=try await loopFadePreviewSamples(trimmed.playerItem)
    #expect(trimSamples.count==36000)
    for i in stride(from:12100,to:35800,by:101) {#expect(abs(trimSamples[i]-originalSamples[i])<0.00001)}
}
