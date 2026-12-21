import Foundation
import Testing
@preconcurrency import AVFoundation
import LifeCore
@testable import LifeMedia

@Test func masterMixLimiterLinksStereoPreservesClockAndNeverBoosts() {
    let settings=MasterLimiterSettings(isEnabled:true,ceilingDBTP:-3,releaseMS:50)
    var limiter=MasterMixLimiter(settings:settings),result:[StereoSample]=[]
    for i in 0..<4800 {
        let value=i==2000 ? 2.0:0.1
        if let sample=limiter.push(.init(left:value,right:-value/2)) {result.append(sample)}
    }
    for _ in 0..<MasterMixLimiter.lookahead {if let sample=limiter.push(.zero) {result.append(sample)}}
    #expect(result.count==4800)
    let ceiling=pow(10,-3.0/20)
    for i in result.indices {
        #expect(abs(result[i].left)<=ceiling+1e-12)
        #expect(abs(result[i].right+result[i].left/2)<1e-12)
        if i != 2000 {#expect(abs(result[i].left)<=0.1+1e-12)}
    }
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func masterMixPreparationLimitsTheSumTruePeakAndKeepsInputBytes() async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-master-service-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("tone.wav"),format=try #require(AVAudioFormat(standardFormatWithSampleRate:48000,channels:2))
    let input=try #require(AVAudioPCMBuffer(pcmFormat:format,frameCapacity:12000));input.frameLength=12000
    for i in 0..<12000 {let value=Float(0.7*sin(Double(i)*Double.pi/2+Double.pi/4));input.floatChannelData![0][i]=value;input.floatChannelData![1][i] = -value/2}
    do {let writer=try AVAudioFile(forWriting:url,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new});try writer.write(from:input)}
    let original=try Data(contentsOf:url),source=AVURLAsset(url:url),composition=AVMutableComposition()
    let track=try #require(try await source.loadTracks(withMediaType:.audio).first)
    var parameters:[AVAudioMixInputParameters]=[]
    for _ in 0..<2 {
        let target=try #require(composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid))
        try target.insertTimeRange(.init(start:.zero,duration:.init(value:12000,timescale:48000)),of:track,at:.zero)
        let parameter=AVMutableAudioMixInputParameters(track:target);parameter.setVolume(1,at:.zero);parameters.append(parameter)
    }
    let mix=AVMutableAudioMix();mix.inputParameters=parameters
    let settings=MasterLimiterSettings(isEnabled:true,ceilingDBTP:-1)
    let output=try await MasterMixPreparation.render(asset:composition,mix:mix,duration:.init(value:1,timescale:4),settings:settings,identity:Data("summed fixture".utf8),directory:root.appendingPathComponent("Cache"))
    let decoded=try AVAudioFile(forReading:output.url),buffer=try #require(AVAudioPCMBuffer(pcmFormat:decoded.processingFormat,frameCapacity:12000))
    try decoded.read(into:buffer);#expect(decoded.length==12000)
    var peak=TruePeakDetector()
    for i in 0..<12000 {
        let left=Double(buffer.floatChannelData![0][i]),right=Double(buffer.floatChannelData![1][i])
        peak.sample(left);#expect(abs(right+left/2)<1e-6)
    }
    let db=20*log10(peak.finishedPeak)
    #expect(db <= -1+0.0001 && db > -1.05)
    #expect(try Data(contentsOf:url)==original)
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.appendingPathComponent("Cache").path).allSatisfy{!$0.hasPrefix(".master-")})
}
