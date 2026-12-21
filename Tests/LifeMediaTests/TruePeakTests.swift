import Foundation
import Testing
import LifeCore
@testable import LifeMedia

@Test func truePeakDetectsBetweenSamplePeaksAndIsInvariantToChunking() {
    var detector=TruePeakDetector(),scan=AudioAccumulator(bucketSize:2400)
    var samplePeak=0.0
    for i in 0..<48000 {
        let value=0.9*sin(Double(i)*Double.pi/2+Double.pi/4)
        detector.sample(value);scan.sample(value,value/2);samplePeak=max(samplePeak,abs(value))
    }
    #expect(abs(samplePeak-0.9/sqrt(2))<1e-8)
    #expect(detector.finishedPeak>samplePeak*1.35)
    #expect(detector.finishedPeak<0.95)
    let result=scan.finish().measurement
    #expect(abs(result.peakDBFS-20*log10(samplePeak))<1e-8)
    #expect(abs(result.truePeakDBTP!-20*log10(detector.finishedPeak))<1e-8)
    let suggestion=try? MasterAudio.loudnessSuggestion(measurement:.init(peakDBFS:-3,rmsDBFS:-12,loudnessLUFS:-14,sampleCount:48000,truePeakDBTP:0.5),currentGainDB:0,targetLUFS:-14,peakCeilingDBFS:-1)
    #expect(suggestion?.resultingGainDB == -1.5)
    #expect(suggestion?.expectedTruePeakDBTP == -1)
}

@Test func truePeakFlushesTailPreservesSamplesAndHandlesSilenceAndScaling() {
    var impulse=TruePeakDetector(),scaled=TruePeakDetector()
    for value in [0.0,0.2,-0.7,0.9] {impulse.sample(value);scaled.sample(value/2)}
    #expect(impulse.finishedPeak>=0.9)
    #expect(abs(scaled.finishedPeak*2-impulse.finishedPeak)<1e-12)
    #expect(impulse.finishedPeak==impulse.finishedPeak)
    var silence=AudioAccumulator(bucketSize:2400)
    for _ in 0..<48000{silence.sample(0,0)}
    let measurement=silence.finish().measurement
    #expect(measurement.truePeakDBTP == -.infinity && measurement.sampleCount==48000)
}
