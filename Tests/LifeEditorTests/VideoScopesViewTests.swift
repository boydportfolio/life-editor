import Testing
import AppKit
import SwiftUI
import CoreVideo
import LifeCore
@testable import LifeEditor

@Test func videoScopeRasterReadsBGRAAndPreservesWaveformSpatialPlacement()throws {
    var buffer:CVPixelBuffer?
    try #require(CVPixelBufferCreate(nil,4,2,kCVPixelFormatType_32BGRA,nil,&buffer)==kCVReturnSuccess)
    let image=try #require(buffer)
    CVPixelBufferLockBaseAddress(image,[])
    let bytes=try #require(CVPixelBufferGetBaseAddress(image)).assumingMemoryBound(to:UInt8.self),stride=CVPixelBufferGetBytesPerRow(image)
    for y in 0..<2{for x in 0..<4{
        let i=y*stride+x*4
        bytes[i]=x>=2 ? 255:0;bytes[i+1]=0;bytes[i+2]=x<2 ? 255:0;bytes[i+3]=255
    }}
    CVPixelBufferUnlockBaseAddress(image,[])
    let display=try VideoScopeRaster.sample(.init(buffer:image,time:1.25,generation:7))
    #expect(display.samples.sampleCount==8 && display.samples.red[255]==4 && display.samples.blue[255]==4)
    #expect(display.samples.luma[54]==4 && display.samples.luma[18]==4)
    #expect(display.waveform.width==128 && display.parade.width==384 && display.waveform.height==128)
    #expect(display.time==1.25 && display.generation==7)
    let data=try #require(display.waveform.dataProvider?.data),pixels=CFDataGetBytePtr(data)!
    #expect(pixels[((127-26)*128)*4+3]==255) // Red at the left edge, luma54.
    #expect(pixels[((127-8)*128+127)*4+3]==255) // Blue at the right edge, luma18.
}

@Test func videoScopeRasterDownsamplesLargeFramesAndRejectsUnsupportedBuffers()throws {
    var buffer:CVPixelBuffer?
    try #require(CVPixelBufferCreate(nil,1024,512,kCVPixelFormatType_32BGRA,nil,&buffer)==kCVReturnSuccess)
    let image=try #require(buffer)
    CVPixelBufferLockBaseAddress(image,[])
    let bytes=try #require(CVPixelBufferGetBaseAddress(image)).assumingMemoryBound(to:UInt8.self),stride=CVPixelBufferGetBytesPerRow(image)
    for y in 0..<512{for x in 0..<1024{let i=y*stride+x*4;bytes[i]=0;bytes[i+1]=0;bytes[i+2]=0;bytes[i+3]=255}}
    CVPixelBufferUnlockBaseAddress(image,[])
    let display=try VideoScopeRaster.sample(.init(buffer:image,time:0))
    #expect(display.samples.sampleCount==512*288 && display.samples.luma[0]==512*288)
    var mono:CVPixelBuffer?
    try #require(CVPixelBufferCreate(nil,4,4,kCVPixelFormatType_OneComponent8,nil,&mono)==kCVReturnSuccess)
    #expect(throws:VideoScopeError.self){try VideoScopeRaster.sample(.init(buffer:try #require(mono),time:0))}
}

@MainActor @Test func videoScopesPopoverFitsAndCannotMutateProject()throws {
    _ = NSApplication.shared
    let store=EditorStore(),baseline=store.document
    #expect(store.captureVideoScopeFrame()==nil)
    let host=NSHostingView(rootView:VideoScopesView(store:store));host.frame=NSRect(x:0,y:0,width:520,height:300)
    host.layoutSubtreeIfNeeded()
    #expect(host.fittingSize.width<=530 && host.fittingSize.height<=340)
    #expect(store.document==baseline)
}

@MainActor @Test func videoScopeMonitorRejectsObsoleteFramesAndRestartsImmediately()async {
    func current(_ generation:Int=3,_ time:Double=1,_ preparing:Bool=false,_ hasItem:Bool=true)->Bool {
        VideoScopeMonitor.isCurrent(frameGeneration:generation,frameTime:time,generation:3,position:1,frameDuration:1/30,preparing:preparing,hasItem:hasItem)
    }
    #expect(current())
    #expect(!current(2))
    #expect(!current(3,1.2))
    #expect(!current(3,1,true))
    #expect(!current(3,1,false,false))
    #expect(!current(3,.nan))
    let store=EditorStore(),monitor=VideoScopeMonitor()
    monitor.start(store:store);monitor.stop();monitor.start(store:store)
    #expect(monitor.isMonitoring)
    for _ in 0..<10{await Task.yield()}
    #expect(monitor.isMonitoring) // Old task cleanup must not clear the replacement.
    monitor.stop()
    #expect(!monitor.isMonitoring && !monitor.available)
}
