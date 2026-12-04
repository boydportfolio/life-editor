import Foundation
import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func extendedVideoSpeedPreviewAndDecodedExportAgreeAtBothLimits()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-video-speed-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let source=root.appendingPathComponent("source.mov")
    let writer=try AVAssetWriter(outputURL:source,fileType:.mov)
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.proRes4444,AVVideoWidthKey:32,AVVideoHeightKey:32])
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:32,kCVPixelBufferHeightKey as String:32])
    writer.add(input);try #require(writer.startWriting());writer.startSession(atSourceTime:.zero)
    let context=CIContext()
    for frame in 0..<60 {
        while !input.isReadyForMoreMediaData{try await Task.sleep(for:.milliseconds(1))}
        var buffer:CVPixelBuffer?
        try #require(CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&buffer)==kCVReturnSuccess)
        let red=Double(frame+1)/64
        context.render(CIImage(color:CIColor(red:red,green:0.2,blue:1-red)).cropped(to:.init(x:0,y:0,width:32,height:32)),to:buffer!)
        try #require(adaptor.append(buffer!,withPresentationTime:.init(value:Int64(frame),timescale:30)))
    }
    input.markAsFinished();writer.endSession(atSourceTime:.init(value:2,timescale:1));await writer.finishWriting()
    try #require(writer.status == .completed)
    let pipeline=MediaPipeline(),asset=try await pipeline.probe(source).asset
    func pixel(_ image:CGImage)->[UInt8]{
        var bytes=[UInt8](repeating:0,count:4)
        let cg=CGContext(data:&bytes,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        cg.draw(image,in:.init(x:0,y:0,width:1,height:1));return bytes
    }
    for speed in [0.1,16.0] {
        let duration:RationalTime=speed<1 ? .init(value:2,timescale:1):.init(value:3,timescale:30)
        let clip=Clip(assetID:asset.id,duration:duration,speed:speed,audioEnabled:false)
        let document=ProjectDocument(sequence:.init(settings:.init(width:32,height:32),tracks:[.init(name:"Video",kind:.video,clips:[clip])]),assets:[asset])
        let prepared=try await pipeline.prepare(.init(document:document))
        let preview=AVAssetImageGenerator(asset:prepared.playerItem.asset);preview.videoComposition=prepared.playerItem.videoComposition
        let output=root.appendingPathComponent("speed-\(speed).mp4")
        try await pipeline.export(.init(document:document),to:output)
        let exported=AVURLAsset(url:output),decoder=AVAssetImageGenerator(asset:AVURLAsset(url:output))
        #expect(abs(try await exported.load(.duration).seconds-duration.seconds)<0.04)
        for generator in [preview,decoder]{generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero}
        let a=pixel(try await preview.image(at:.zero).image),b=pixel(try await decoder.image(at:.zero).image)
        let frame=CMTime(value:speed<1 ? 30:2,timescale:30)
        let c=pixel(try await preview.image(at:frame).image),d=pixel(try await decoder.image(at:frame).image)
        #expect(zip(a,c).prefix(3).contains{abs(Int($0)-Int($1))>4})
        for channel in 0..<3{#expect(abs(Int(a[channel])-Int(b[channel]))<16);#expect(abs(Int(c[channel])-Int(d[channel]))<16)}
    }
}
