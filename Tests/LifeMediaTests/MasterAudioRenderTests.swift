import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func masterAttenuationPreservesSummedPCMPreviewMeterExportAndLoudness()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-master-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("tone.wav"),format=try #require(AVAudioFormat(standardFormatWithSampleRate:48000,channels:2))
    let buffer=try #require(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000));buffer.frameLength=48000
    for frame in 0..<48000 {
        let wave=Float(sin(Double(frame)*2 * .pi*1000/48000))
        buffer.floatChannelData![0][frame]=wave*0.75;buffer.floatChannelData![1][frame]=wave*0.25
    }
    do{let file=try AVAudioFile(forWriting:url,settings:format.settings);try file.write(from:buffer)}
    let bytes=try Data(contentsOf:url),asset=MediaAsset(url:url,kind:.audio,duration:.init(value:1,timescale:1))
    let first=Clip(assetID:asset.id,duration:asset.duration),second=Clip(assetID:asset.id,duration:asset.duration)
    let original=ProjectDocument(sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"A",kind:.audio,clips:[first]),.init(name:"B",kind:.audio,clips:[second])]),assets:[asset])
    let pipeline=MediaPipeline(),before=try await pipeline.measure(.init(document:original))
    #expect(abs(before.peakDBFS-20*log10(1.5))<0.02)
    let attenuated=try MasterAudio.settingGain(-6,in:original),snapshot=ProjectSnapshot(document:attenuated)
    let measured=try await pipeline.measure(snapshot)
    #expect(abs(measured.peakDBFS-before.peakDBFS+6)<0.02)
    let measuredLUFS=try #require(measured.loudnessLUFS),beforeLUFS=try #require(before.loudnessLUFS)
    #expect(abs(measuredLUFS-beforeLUFS+6)<0.02)
    let item=try await pipeline.prepare(snapshot).playerItem
    let live=try await PlaybackAudioMeter.read(PlaybackMeterSource(item:item),at:.init(value:1,timescale:2))
    #expect(abs(live.frame.leftDBFS-measured.peakDBFS)<0.02)
    #expect(abs(live.frame.rightDBFS-(20*log10(0.5)-6))<0.02)
    let package=root.appendingPathComponent("Mix.lifeedit");try ProjectPackage.write(attenuated,to:package)
    #expect(try ProjectPackage.read(from:package)==attenuated)
    let output=root.appendingPathComponent("mix.wav");try await pipeline.export(snapshot,to:output,options:.init(format:.wav))
    let decoded=try AVAudioFile(forReading:output),samples=try #require(AVAudioPCMBuffer(pcmFormat:decoded.processingFormat,frameCapacity:AVAudioFrameCount(decoded.length)))
    try decoded.read(into:samples);#expect(samples.frameLength==48000)
    let gain=pow(10,-6.0/20)
    for index in stride(from:0,to:48000,by:137) {
        let wave=sin(Double(index)*2 * .pi*1000/48000)
        #expect(abs(Double(samples.floatChannelData![0][index])-wave*1.5*gain)<0.0001)
        #expect(abs(Double(samples.floatChannelData![1][index])-wave*0.5*gain)<0.0001)
    }
    let target=try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:-6,targetLUFS:-23)
    let matched=try MasterAudio.settingGain(target.resultingGainDB,in:attenuated)
    let after=try await pipeline.measure(.init(document:matched))
    let afterLUFS=try #require(after.loudnessLUFS)
    #expect(abs(afterLUFS-target.expectedLUFS)<0.02)
    #expect(abs(after.peakDBFS-target.expectedPeakDBFS)<0.02)
    // Rebuilding the session-only audition mix must retain the saved master
    // attenuation rather than returning a camera to unity output.
    var alternate=asset;alternate.id=UUID()
    let group=MulticamGroup(angleAssetIDs:[asset.id,alternate.id],masterAudioAssetID:asset.id)
    let multicam=ProjectDocument(sequence:.init(settings:attenuated.sequence.settings,tracks:[
        .init(name:"Master",kind:.audio,clips:[first]),
        .init(name:"Alternate",kind:.audio,clips:[.init(assetID:alternate.id,duration:asset.duration)])
    ],multicamGroups:[group]),assets:[asset,alternate])
    let auditionItem=try await pipeline.prepare(.init(document:multicam)).playerItem
    let stored=try await PlaybackAudioMeter.read(PlaybackMeterSource(item:auditionItem),at:.init(value:1,timescale:2))
    #expect(abs(stored.frame.leftDBFS-(20*log10(0.75)-6))<0.02)
    pipeline.auditionAudio(assetID:alternate.id,on:auditionItem)
    let auditioned=try await PlaybackAudioMeter.read(PlaybackMeterSource(item:auditionItem),at:.init(value:1,timescale:2))
    #expect(abs(auditioned.frame.leftDBFS-stored.frame.leftDBFS)<0.02)
    pipeline.auditionAudio(assetID:nil,on:auditionItem)
    let restored=try await PlaybackAudioMeter.read(PlaybackMeterSource(item:auditionItem),at:.init(value:1,timescale:2))
    #expect(abs(restored.frame.leftDBFS-stored.frame.leftDBFS)<0.02)
    var limited=original
    limited.assets.append(.init(url:root.appendingPathComponent("offline.wav"),kind:.audio,duration:asset.duration))
    limited.sequence.settings.masterLimiter = .init(isEnabled:true,ceilingDBTP:-3)
    let limitedSnapshot=ProjectSnapshot(document:limited)
    let limitedMeasured=try await pipeline.measure(limitedSnapshot)
    let limitedTruePeak=try #require(limitedMeasured.truePeakDBTP)
    #expect(abs(limitedTruePeak+3)<0.03)
    let limitedItem=try await pipeline.prepare(limitedSnapshot).playerItem
    let limitedLive=try await PlaybackAudioMeter.read(PlaybackMeterSource(item:limitedItem),at:.init(value:1,timescale:2))
    #expect(abs(limitedLive.frame.leftDBFS-limitedMeasured.peakDBFS)<0.03)
    let limitedOutput=root.appendingPathComponent("limited.wav")
    try await pipeline.export(limitedSnapshot,to:limitedOutput,options:.init(format:.wav))
    let limitedFile=try AVAudioFile(forReading:limitedOutput)
    let limitedSamples=try #require(AVAudioPCMBuffer(pcmFormat:limitedFile.processingFormat,frameCapacity:48000))
    try limitedFile.read(into:limitedSamples)
    #expect(limitedFile.length==48000)
    var limitedDetector=TruePeakDetector()
    for frame in 0..<Int(limitedSamples.frameLength) {
        limitedDetector.sample(Double(limitedSamples.floatChannelData![0][frame]))
    }
    #expect(abs(20*log10(limitedDetector.finishedPeak)-limitedTruePeak)<0.03)
    #expect(try Data(contentsOf:url)==bytes)
}
