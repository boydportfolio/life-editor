import Foundation
import Testing
import CoreGraphics
import LifeCore
@testable import LifeEditor

@MainActor @Test func trimPreviewCoalescesRequestsAndNeverDisplaysObsoleteFrame()async throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/trim.mov"),kind:.video,duration:.init(value:10,timescale:1))
    let first=TrimFramePreview(asset:asset,sourceTime:.zero,incoming:true)
    let last=TrimFramePreview(asset:asset,sourceTime:.init(value:9,timescale:1),incoming:false)
    let context=try #require(CGContext(data:nil,width:2,height:2,bitsPerComponent:8,bytesPerRow:8,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
    let image=try #require(context.makeImage())
    var started:[RationalTime]=[],resume:CheckedContinuation<CGImage,Never>?
    let loader=TrimFramePreviewLoader{request in
        started.append(request.sourceTime)
        if request==first{return await withCheckedContinuation{resume=$0}}
        return image
    }
    loader.request(first)
    for _ in 0..<1000{if resume != nil{break};await Task.yield()}
    let continuation=try #require(resume)
    for tick in 1...9{loader.request(.init(asset:asset,sourceTime:.init(value:Int64(tick),timescale:1),incoming:false))}
    #expect(started==[.zero]);#expect(loader.image==nil)
    continuation.resume(returning:image)
    for _ in 0..<1000{if !loader.loading{break};await Task.yield()}
    #expect(started==[.zero,last.sourceTime]);#expect(loader.image != nil && !loader.loading)
    loader.request(nil);#expect(loader.image==nil && !loader.loading)
}

@MainActor @Test func trimPreviewCancellationDoesNotPublishLateNativeResult()async throws {
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/trim.mov"),kind:.video,duration:.init(value:1,timescale:1)),request=TrimFramePreview(asset:asset,sourceTime:.zero,incoming:true)
    let context=try #require(CGContext(data:nil,width:2,height:2,bitsPerComponent:8,bytesPerRow:8,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)),image=try #require(context.makeImage())
    var resume:CheckedContinuation<CGImage,Never>?
    let loader=TrimFramePreviewLoader{_ in await withCheckedContinuation{resume=$0}}
    loader.request(request)
    for _ in 0..<1000{if resume != nil{break};await Task.yield()}
    let continuation=try #require(resume)
    loader.cancel();continuation.resume(returning:image)
    for _ in 0..<20{await Task.yield()}
    #expect(loader.image==nil && !loader.loading)
}
