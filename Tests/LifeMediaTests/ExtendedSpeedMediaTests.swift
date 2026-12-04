import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@Test func extendedVarispeedFactorsStayInsideNativeUnitLimits() {
    for speed in [0.1,0.123456,0.25,1,4,7.3,16] {
        let factors=AudioRetime.varispeedRates(for:speed)
        #expect(factors.allSatisfy{(0.25...4).contains($0)})
        #expect(abs(factors.reduce(1,*)-speed)<0.0000001)
    }
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func extendedConstantSpeedNativeAudioPreviewAndExportKeepDurationAndPitchIntent()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-extended-speed-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("tone.wav")
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    var file:AVAudioFile?=try AVAudioFile(forWriting:url,settings:format.settings)
    let count=192000,buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count))!
    buffer.frameLength=AVAudioFrameCount(count)
    for frame in 0..<count {let value=Float(sin(Double(frame)*2 * .pi*100/48000)*0.2);for channel in 0..<2{buffer.floatChannelData![channel][frame]=value}}
    try file!.write(from:buffer);file=nil
    let pipeline=MediaPipeline(),asset=try await pipeline.probe(url).asset
    for speed in [0.1,16.0] {
        for pitch in [false,true] {
            let duration:RationalTime=speed<1 ? .init(value:2,timescale:1):.init(value:1,timescale:5)
            let clip=Clip(assetID:asset.id,duration:duration,speed:speed,preservesPitch:pitch)
            let document=ProjectDocument(sequence:.init(settings:.init(width:32,height:32),tracks:[.init(name:"Tone",kind:.audio,clips:[clip])]),assets:[asset])
            let prepared=try await pipeline.prepare(.init(document:document))
            let previewDuration=try await prepared.playerItem.asset.load(.duration)
            #expect(abs(previewDuration.seconds-duration.seconds)<0.0001)
            let output=root.appendingPathComponent("speed-\(speed)-\(pitch).wav")
            try await pipeline.export(.init(document:document),to:output,options:.init(format:.wav))
            let result=try AVAudioFile(forReading:output)
            #expect(abs(Double(result.length)/result.processingFormat.sampleRate-duration.seconds)<0.0001)
            let samples=AVAudioPCMBuffer(pcmFormat:result.processingFormat,frameCapacity:AVAudioFrameCount(result.length))!
            try result.read(into:samples)
            let start=Int(result.length)/4,end=Int(result.length)*3/4
            let values=(start..<end).map{samples.floatChannelData![0][$0]}
            #expect(values.contains{abs($0)>0.01})
            let crossings=zip(values,values.dropFirst()).filter{$0<0 && $1>=0}.count
            let frequency=Double(crossings)/(Double(values.count)/48000)
            let wanted=pitch ? 100:100*speed
            #expect(abs(frequency-wanted)<max(12,wanted*0.1))
        }
    }
}
