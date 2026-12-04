import Foundation
import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

private func renderCubeText(swap:Bool=false)->String {
    var text="TITLE \"Swap red blue\"\nLUT_3D_SIZE 2\n"
    for b in 0...1{for g in 0...1{for r in 0...1{text+="\(swap ? b:r) \(g) \(swap ? r:b)\n"}}}
    return text
}
private func renderCube(swap:Bool=false)throws->CubeLUT {
    try CubeLUT.parse(Data(renderCubeText(swap:swap).utf8),fallbackName:"Cube")
}
private func cubePixel(_ image:CIImage)->[Float] {
    let space=CGColorSpace(name:CGColorSpace.linearSRGB)!,context=CIContext(options:[.workingColorSpace:CGColorSpace(name:CGColorSpace.linearSRGB)!])
    var pixel=[Float](repeating:0,count:4)
    pixel.withUnsafeMutableBytes{context.render(image,toBitmap:$0.baseAddress!,rowBytes:16,bounds:CGRect(x:0,y:0,width:1,height:1),format:.RGBAf,colorSpace:space)}
    return pixel
}
@Test func cubeLUTIdentitySwapStrengthAndBypassPreservePremultipliedAlpha()throws {
    let identity=try renderCube(),swap=try renderCube(swap:true)
    for alpha in [0.0,0.5,1.0] {
        let source=CIImage(color:CIColor(red:0.7,green:0.3,blue:0.1,alpha:alpha)).cropped(to:.init(x:0,y:0,width:4,height:4)),before=cubePixel(source)
        let neutral=cubePixel(EffectRenderer.apply([.init(stableID:CubeLUT.stableID,cubeLUT:identity)],to:source))
        for channel in 0..<4{#expect(abs(neutral[channel]-before[channel])<0.003)}
        var effect=EffectInstance(stableID:CubeLUT.stableID,cubeLUT:swap)
        let full=cubePixel(EffectRenderer.apply([effect],to:source))
        #expect(abs(full[0]-before[2])<0.003);#expect(abs(full[2]-before[0])<0.003);#expect(abs(full[3]-before[3])<0.0001)
        effect.strength=0.5
        let half=cubePixel(EffectRenderer.apply([effect],to:source))
        for channel in 0..<4{#expect(abs(half[channel]-(before[channel]+full[channel])/2)<0.003)}
        effect.isEnabled=false;#expect(cubePixel(EffectRenderer.apply([effect],to:source))==before)
        effect.isEnabled=true;effect.strength=0;#expect(cubePixel(EffectRenderer.apply([effect],to:source))==before)
    }
}
@MainActor @Test func cubeLUTSavedReopenedNativePreviewAndExportAgreeWithoutOriginalLUT()async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-lut-export-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let lutURL=root.appendingPathComponent("look.cube")
    let lut=try renderCube(swap:true)
    try Data(renderCubeText(swap:true).utf8).write(to:lutURL)
    let base=Clip(duration:.init(value:1,timescale:1),graphic:.shape(.init(kind:.rectangle,rect:.init(x:0,y:0,width:1,height:1),fill:.init(red:1,green:0,blue:0),strokeWidth:0)))
    let grade=Clip(duration:.init(value:1,timescale:1),effects:[.init(stableID:CubeLUT.stableID,cubeLUT:lut)])
    let document=ProjectDocument(sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"Red",kind:.shape,clips:[base]),.init(name:"LUT",kind:.adjustment,clips:[grade])]))
    let package=root.appendingPathComponent("Portable.lifeedit");try ProjectPackage.write(document,to:package)
    try FileManager.default.removeItem(at:lutURL)
    let reopened=try ProjectPackage.read(from:package);#expect(reopened==document)
    let pipeline=MediaPipeline(),snapshot=ProjectSnapshot(document:reopened),prepared=try await pipeline.prepare(snapshot)
    let preview=AVAssetImageGenerator(asset:prepared.playerItem.asset);preview.videoComposition=prepared.playerItem.videoComposition
    let output=root.appendingPathComponent("graded.mov");try await pipeline.export(snapshot,to:output,options:.init(format:.proRes))
    let time=CMTime(value:1,timescale:2),decoder=AVAssetImageGenerator(asset:AVURLAsset(url:output))
    let a=cubePixel(CIImage(cgImage:try await preview.image(at:time).image)),b=cubePixel(CIImage(cgImage:try await decoder.image(at:time).image))
    #expect(a[2]>0.9 && a[0]<0.05 && a[1]<0.05)
    for channel in 0..<4{#expect(abs(a[channel]-b[channel])<0.04)}
}

@Test func cubeLUTDisplaySRGBMidtoneAndLiftedBlackPreserveAlpha()throws {
    let text="LUT_3D_SIZE 2\n"+Array(repeating:"0.5 0.5 0.5",count:8).joined(separator:"\n")
    let lut=try CubeLUT.parse(Data(text.utf8),fallbackName:"Middle gray")
    let effect=EffectInstance(stableID:CubeLUT.stableID,cubeLUT:lut)
    // CI's native sRGB cube/color-space conversion differs from the analytic
    // transfer by ~0.00182 linear on this GPU. 0.003 remains under one encoded
    // 8-bit sRGB level here and distinguishes 0.214 linear from a wrong 0.5.
    let expected:Float=Float(pow((0.5+0.055)/1.055,2.4))
    for alpha in [0.0,0.5,1.0] {
        let input=CIImage(color:CIColor(red:0,green:0,blue:0,alpha:alpha)).cropped(to:.init(x:0,y:0,width:4,height:4))
        let result=cubePixel(EffectRenderer.apply([effect],to:input))
        #expect(abs(result[3]-Float(alpha))<0.0001)
        for channel in 0..<3{#expect(abs(result[channel]-expected*Float(alpha))<0.003)}
    }
}
