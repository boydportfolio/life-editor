import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@Test func customExportEncodingBoundsAndSourceCompatibility()throws {
    let defaults=ExportOptions()
    try defaults.validate()
    #expect(defaults.videoBitRate==nil && defaults.audioBitRate==192000)
    let options=ExportOptions(format:.hevc,width:3840,height:2160,frameRate:.init(numerator:60000,denominator:1001),videoBitRate:40_000_000,audioBitRate:320000)
    try options.validate()
    let source=ProjectDocument()
    let changed=options.applying(to:source)
    #expect(source.sequence.settings.width==1920)
    #expect(changed.sequence.settings.width==3840 && changed.sequence.settings.height==2160)
    #expect(changed.sequence.settings.frameRate==FrameRate(numerator:60000,denominator:1001))
    for bad in [ExportOptions(width:1),ExportOptions(width:16386),ExportOptions(height:1081),ExportOptions(width:16384,height:16384),ExportOptions(videoBitRate:0),ExportOptions(videoBitRate:Int.max),ExportOptions(audioBitRate:0),ExportOptions(audioBitRate:Int.max)] {
        #expect(throws:(any Error).self){try bad.validate()}
    }
    var bad=ExportOptions(frameRate:.init())
    bad.frameRate?.denominator=0
    #expect(throws:(any Error).self){try bad.validate()}
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func customExportResolutionClockAndEncodingProduceNativeMediaAndPreserveSource()async throws {
    let directory=FileManager.default.temporaryDirectory.appendingPathComponent("life-custom-delivery-\(UUID())")
    try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:directory)}
    let toneURL=directory.appendingPathComponent("tone.wav")
    let format=try #require(AVAudioFormat(standardFormatWithSampleRate:48000,channels:2))
    let buffer=try #require(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:24000));buffer.frameLength=24000
    for i in 0..<24000{let value=Float(sin(Double(i)*2 * .pi*440/48000))*0.1;buffer.floatChannelData![0][i]=value;buffer.floatChannelData![1][i]=value}
    do{let file=try AVAudioFile(forWriting:toneURL,settings:format.settings);try file.write(from:buffer)}
    let duration=RationalTime(value:1,timescale:2),audio=MediaAsset(url:toneURL,kind:.audio,duration:duration)
    let picture=Clip(duration:duration,graphic:.shape(.init(kind:.rectangle,rect:.init(x:0,y:0,width:1,height:1),fill:.init(red:1,green:0,blue:0),strokeWidth:0)))
    let document=ProjectDocument(sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"Picture",kind:.shape,clips:[picture]),.init(name:"Audio",kind:.audio,clips:[.init(assetID:audio.id,duration:duration)])]),assets:[audio])
    let bytes=try document.encoded(),snapshot=ProjectSnapshot(document:document)
    let options=ExportOptions(format:.h264,width:100,height:180,frameRate:.init(numerator:24000,denominator:1001),videoBitRate:1_000_000,audioBitRate:128000)
    let destination=directory.appendingPathComponent("custom.mp4")
    try await MediaPipeline().export(snapshot,to:destination,options:options)
    let result=AVURLAsset(url:destination)
    let image=try await AVAssetImageGenerator(asset:result).image(at:CMTime(value:1,timescale:4)).image
    #expect(image.width==100 && image.height==180)
    let video=try #require(try await result.loadTracks(withMediaType:.video).first)
    // nominalFrameRate can be 24 for twelve frames in a half-second range;
    // verify actual presentation intervals instead of that short-range average.
    let reader=try AVAssetReader(asset:result)
    let output=AVAssetReaderTrackOutput(track:video,outputSettings:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
    reader.add(output)
    let io=BlockingAssetReader(reader:reader,output:output,label:"life.custom-export-clock-test")
    var stamps:[CMTime]=[]
    do{
        try await io.start()
        while let sample=try await io.next().buffer{if CMSampleBufferGetNumSamples(sample)>0{stamps.append(CMSampleBufferGetPresentationTimeStamp(sample))}}
        try await io.requireCompleted()
    }catch{await io.cancelAndWait();throw error}
    await io.cancelAndWait()
    stamps.sort{CMTimeCompare($0,$1)<0}
    #expect(stamps.count>=10)
    for (left,right) in zip(stamps,stamps.dropFirst()) {
        #expect(CMTimeCompare(CMTimeSubtract(right,left),CMTime(value:1001,timescale:24000))==0)
    }
    #expect(try await result.loadTracks(withMediaType:.audio).count==1)
    #expect(try document.encoded()==bytes)
    let preserved=Data("existing delivery".utf8);try preserved.write(to:destination)
    do{try await MediaPipeline().export(snapshot,to:destination,options:.init(videoBitRate:0));Issue.record("Invalid bitrate exported")}
    catch{}
    #expect(try Data(contentsOf:destination)==preserved)
}
