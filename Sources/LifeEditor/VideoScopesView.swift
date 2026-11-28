import SwiftUI
import CoreVideo
import LifeCore

struct VideoScopeFrame:@unchecked Sendable {
    let buffer:CVPixelBuffer
    let time:Double
    var generation:Int=0
}
struct VideoScopeDisplay:@unchecked Sendable {
    let samples:VideoScopeSamples
    let waveform:CGImage
    let parade:CGImage
    let time:Double
    let generation:Int
}
enum VideoScopeError:Error {case unsupportedFrame}

enum VideoScopeRaster {
    /// Read only a bounded, uniform subset of the actual opaque Rec.709 viewer
    /// buffer. No proxy or source thumbnail is substituted for the composition.
    static func sample(_ frame:VideoScopeFrame)throws->VideoScopeDisplay {
        try Task.checkCancellation()
        let buffer=frame.buffer,width=CVPixelBufferGetWidth(buffer),height=CVPixelBufferGetHeight(buffer)
        guard width>0,height>0,width<=16384,height<=16384,CVPixelBufferGetPixelFormatType(buffer)==kCVPixelFormatType_32BGRA else{throw VideoScopeError.unsupportedFrame}
        guard CVPixelBufferLockBaseAddress(buffer,.readOnly)==kCVReturnSuccess else{throw VideoScopeError.unsupportedFrame}
        defer{CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
        guard let base=CVPixelBufferGetBaseAddress(buffer) else{throw VideoScopeError.unsupportedFrame}
        let stride=CVPixelBufferGetBytesPerRow(buffer),bytes=base.assumingMemoryBound(to:UInt8.self)
        let sampledWidth=min(512,width),sampledHeight=min(288,height)
        var rgba=[UInt8](repeating:0,count:sampledWidth*sampledHeight*4)
        for y in 0..<sampledHeight {
            try Task.checkCancellation()
            let sourceY=min(height-1,y*height/sampledHeight)
            for x in 0..<sampledWidth {
                let source=sourceY*stride+min(width-1,x*width/sampledWidth)*4,target=(y*sampledWidth+x)*4
                rgba[target]=bytes[source+2];rgba[target+1]=bytes[source+1];rgba[target+2]=bytes[source];rgba[target+3]=bytes[source+3]
            }
        }
        let samples=try VideoScopeSamples.analyze(rgba:rgba,width:sampledWidth,height:sampledHeight)
        return .init(samples:samples,waveform:try image([samples.lumaWaveform],colors:[(1,1,1)]),
                     parade:try image([samples.redWaveform,samples.greenWaveform,samples.blueWaveform],colors:[(1,0.15,0.15),(0.15,1,0.15),(0.15,0.3,1)]),time:frame.time,generation:frame.generation)
    }
    private static func image(_ planes:[[Int]],colors:[(Double,Double,Double)])throws->CGImage {
        let width=128*planes.count,height=128
        var bytes=[UInt8](repeating:0,count:width*height*4)
        for (channel,plane) in planes.enumerated() {
            let maximum=max(1,plane.max() ?? 1),color=colors[channel]
            for y in 0..<128 {for x in 0..<128 {
                let count=plane[y*128+x];guard count>0 else{continue}
                let intensity=min(1,sqrt(Double(count)/Double(maximum))),offset=((127-y)*width+channel*128+x)*4
                bytes[offset]=UInt8((255*color.0*intensity).rounded());bytes[offset+1]=UInt8((255*color.1*intensity).rounded());bytes[offset+2]=UInt8((255*color.2*intensity).rounded());bytes[offset+3]=255
            }}
        }
        guard let provider=CGDataProvider(data:Data(bytes) as CFData),let image=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent) else{throw VideoScopeError.unsupportedFrame}
        return image
    }
}

@MainActor final class VideoScopeMonitor:ObservableObject {
    @Published private(set) var display:VideoScopeDisplay?
    @Published private(set) var available=false
    private var job:Task<Void,Never>?
    private var runID:UUID?
    var isMonitoring:Bool{job != nil}
    static func isCurrent(frameGeneration:Int,frameTime:Double,generation:Int,position:Double,frameDuration:Double,preparing:Bool,hasItem:Bool)->Bool {
        !preparing && hasItem && frameGeneration==generation && position.isFinite && frameTime.isFinite && frameDuration.isFinite && frameDuration>0 && abs(frameTime-position)<=frameDuration*1.5
    }
    private func isCurrent(_ display:VideoScopeDisplay,store:EditorStore)->Bool {
        let position=store.playing ? store.player.currentTime().seconds:store.playheadTime.seconds
        return Self.isCurrent(frameGeneration:display.generation,frameTime:display.time,generation:store.scopeRenderGeneration,position:position,frameDuration:store.document.sequence.settings.frameRate.frameDuration.seconds,preparing:store.preparing,hasItem:store.player.currentItem != nil)
    }
    func start(store:EditorStore){
        guard job==nil else{return}
        let identity=UUID();runID=identity
        job=Task{@MainActor in
            defer{if runID==identity{job=nil;runID=nil}}
            while !Task.isCancelled {
                if let frame=store.captureVideoScopeFrame() {
                    let decode=Task.detached(priority:.utility){try VideoScopeRaster.sample(frame)}
                    let result=try? await withTaskCancellationHandler{try await decode.value}onCancel:{decode.cancel()}
                    if !Task.isCancelled,runID==identity{
                        if let result,isCurrent(result,store:store){display=result;available=true}else{available=false}
                    }
                }else if let previous=display {
                    available=isCurrent(previous,store:store)
                }else{available=false}
                do{try await Task.sleep(for:.milliseconds(500))}catch{break}
            }
        }
    }
    func stop(){job?.cancel();job=nil;runID=nil;available=false}
}

struct VideoScopesView:View {
    let store:EditorStore
    @StateObject private var monitor=VideoScopeMonitor()
    @AppStorage("videoScopeMode") private var mode="histogram"
    var body:some View {
        VStack(spacing:10){
            HStack{Text("Video scopes").font(.headline);Spacer();Picker("Scope",selection:$mode){Text("Histogram").tag("histogram");Text("Waveform").tag("waveform");Text("RGB Parade").tag("parade")}.pickerStyle(.segmented).frame(width:340)}
            ZStack {
                Color.black
                if let display=monitor.display {
                    if mode=="histogram" {histogram(display.samples).opacity(monitor.available ? 1:0.3)}
                    else {Image(decorative:mode=="parade" ? display.parade:display.waveform,scale:1).resizable().interpolation(.none).padding(.horizontal,28).padding(.vertical,14).opacity(monitor.available ? 1:0.3)}
                    grid
                }else{Image(systemName:"chart.bar.xaxis").font(.largeTitle).foregroundStyle(.secondary)}
            }.frame(height:220).clipShape(RoundedRectangle(cornerRadius:6)).accessibilityLabel(mode=="parade" ? "RGB parade":mode=="waveform" ? "Luma waveform":"RGB and luma histogram")
            HStack {
                Text(monitor.available ? "SDR Rec.709 · sampled viewer code values":"Seek to a visible frame").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let display=monitor.display,monitor.available{Text(String(format:"%.3f s",display.time)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)}
            }
        }.padding(14).frame(width:520).onAppear{monitor.start(store:store)}.onDisappear{monitor.stop()}
    }
    private var grid:some View {
        Canvas{context,size in
            let box=CGRect(x:28,y:14,width:size.width-56,height:size.height-28)
            for i in 0...4 {
                let y=box.maxY-Double(i)/4*box.height
                var line=Path();line.move(to:.init(x:box.minX,y:y));line.addLine(to:.init(x:box.maxX,y:y))
                context.stroke(line,with:.color(.white.opacity(0.1)),lineWidth:1)
                if mode != "histogram"{context.draw(Text(String(Int((Double(i)*255/4).rounded()))).font(.system(size:8,design:.monospaced)).foregroundColor(.secondary),at:.init(x:box.minX-4,y:y),anchor:.trailing)}
            }
            if mode=="histogram"{for i in 0...2{context.draw(Text(String(i*128-(i==2 ? 1:0))).font(.system(size:8,design:.monospaced)).foregroundColor(.secondary),at:.init(x:box.minX+Double(i)/2*box.width,y:box.maxY+7))}}
            if mode=="parade" {for (i,name) in ["R","G","B"].enumerated(){context.draw(Text(name).font(.system(size:9,weight:.medium)).foregroundColor(.secondary),at:.init(x:box.minX+(Double(i)+0.5)/3*box.width,y:box.minY-7))}}
        }.allowsHitTesting(false)
    }
    private func histogram(_ samples:VideoScopeSamples)->some View {
        Canvas{context,size in
            let channels=[samples.luma,samples.red,samples.green,samples.blue],colors:[Color]=[.white.opacity(0.5),.red,.green,.blue]
            let maximum=Double(max(1,channels.flatMap{$0}.max() ?? 1))
            for (index,bins) in channels.enumerated(){
                var path=Path()
                for code in 0..<256 {
                    let point=CGPoint(x:28+Double(code)/255*(size.width-56),y:size.height-14-(Double(bins[code])/maximum)*(size.height-28))
                    if code==0{path.move(to:point)}else{path.addLine(to:point)}
                }
                context.stroke(path,with:.color(colors[index]),lineWidth:1)
            }
        }
    }
}
