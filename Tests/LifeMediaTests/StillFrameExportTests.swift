import Testing
import Foundation
import ImageIO
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func stillFrameExportUsesCompositionAndPreservesOriginalsAndDestinationOnFailure()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-still-frame-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let clip=Clip(duration:.init(value:1,timescale:1),graphic:.shape(.init(kind:.rectangle,rect:.init(x:0,y:0,width:1,height:1),fill:.init(red:1,green:0,blue:0),strokeWidth:0)))
    let project=ProjectDocument(sequence:.init(settings:.init(width:100,height:180),tracks:[.init(name:"Picture",kind:.shape,clips:[clip])]))
    let output=root.appendingPathComponent("frame.png"),pipeline=MediaPipeline(),snapshot=ProjectSnapshot(document:project)
    try await pipeline.exportStillFrame(snapshot,at:.init(value:1,timescale:2),to:output)
    let source=try #require(CGImageSourceCreateWithURL(output as CFURL,nil)),image=try #require(CGImageSourceCreateImageAtIndex(source,0,nil))
    #expect(image.width==100 && image.height==180)
    var pixel=[UInt8](repeating:0,count:4)
    CIContext().render(CIImage(cgImage:image),toBitmap:&pixel,rowBytes:4,bounds:CGRect(x:50,y:90,width:1,height:1),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
    let prepared=try await pipeline.prepare(snapshot,useProxies:false)
    let generator=AVAssetImageGenerator(asset:prepared.playerItem.asset)
    generator.videoComposition=prepared.playerItem.videoComposition
    generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero
    let preview=try await generator.image(at:CMTime(value:1,timescale:2)).image
    var reference=[UInt8](repeating:0,count:4)
    CIContext().render(CIImage(cgImage:preview),toBitmap:&reference,rowBytes:4,bounds:CGRect(x:50,y:90,width:1,height:1),format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
    #expect(pixel==reference)
    #expect(Int(pixel[0])-Int(pixel[1])>150 && Int(pixel[0])-Int(pixel[2])>150)
    let bytes=try Data(contentsOf:output)
    do{try await pipeline.exportStillFrame(snapshot,at:project.sequence.duration,to:output);Issue.record("Out-of-range still exported")}catch{}
    #expect(try Data(contentsOf:output)==bytes)
    let cancelled=Task{try await pipeline.exportStillFrame(snapshot,at:.zero,to:output)};cancelled.cancel()
    do{try await cancelled.value;Issue.record("Cancelled still exported")}catch is CancellationError{}
    #expect(try Data(contentsOf:output)==bytes)
    var protected=project;protected.assets=[.init(url:output,kind:.image,duration:.init(value:1,timescale:1))]
    do{try await pipeline.exportStillFrame(.init(document:protected),at:.zero,to:output);Issue.record("Original overwritten")}catch MediaError.protectsOriginal{}
    #expect(try Data(contentsOf:output)==bytes)
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.path)==["frame.png"])
}
