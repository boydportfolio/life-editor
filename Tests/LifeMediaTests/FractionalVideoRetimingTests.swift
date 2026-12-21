import Foundation
import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func fractionalVideoRetimingDoesNotRoundSourceFrameSelectionToAudioSamples()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-fractional-retime-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("NTSC.mov"),rate=FrameRate(numerator:30000,denominator:1001)
    let writer=try AVAssetWriter(outputURL:url,fileType:.mov)
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.proRes4444,AVVideoWidthKey:32,AVVideoHeightKey:32])
    input.mediaTimeScale=30000;writer.movieTimeScale=30000
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:32,kCVPixelBufferHeightKey as String:32])
    writer.add(input);try #require(writer.startWriting());writer.startSession(atSourceTime:.zero)
    let context=CIContext()
    for frame in 0..<30 {
        while !input.isReadyForMoreMediaData{try await Task.sleep(for:.milliseconds(1))}
        var buffer:CVPixelBuffer?;try #require(CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&buffer)==kCVReturnSuccess)
        let level=Double(frame+1)/32
        context.render(CIImage(color:CIColor(red:level,green:0.2,blue:1-level)).cropped(to:.init(x:0,y:0,width:32,height:32)),to:buffer!)
        try #require(adaptor.append(buffer!,withPresentationTime:rate.time(forFrame:Int64(frame)).cmTime))
    }
    input.markAsFinished();writer.endSession(atSourceTime:.init(value:1,timescale:1));await writer.finishWriting()
    try #require(writer.status == .completed)
    let source=MediaAsset(url:url,kind:.video,duration:.init(value:1,timescale:1))
    let recipe=DerivedMediaRecipe(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.speedRamp(startRate:3,endRate:3),videoFrameRate:rate)
    let prepared=try await RetimedMedia.prepare(source:source,recipe:recipe,directory:root.appendingPathComponent("Required"))
    let original=AVAssetImageGenerator(asset:AVURLAsset(url:url)),changed=AVAssetImageGenerator(asset:AVURLAsset(url:prepared.preparedURL!))
    for generator in [original,changed]{generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero}
    func pixel(_ image:CGImage)->[UInt8]{var bytes=[UInt8](repeating:0,count:4);let cg=CGContext(data:&bytes,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!;cg.draw(image,in:.init(x:0,y:0,width:1,height:1));return bytes}
    let expected=pixel(try await original.image(at:rate.time(forFrame:6).cmTime).image)
    let previous=pixel(try await original.image(at:rate.time(forFrame:5).cmTime).image)
    let actual=pixel(try await changed.image(at:rate.time(forFrame:2).cmTime).image)
    #expect(zip(expected,previous).map{abs(Int($0)-Int($1))}.max()!>4)
    for channel in 0..<3{#expect(abs(Int(actual[channel])-Int(expected[channel]))<4)}
}
