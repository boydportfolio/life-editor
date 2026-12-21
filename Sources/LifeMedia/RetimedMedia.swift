import Foundation
@preconcurrency import AVFoundation
import LifeCore

/// Required full-quality media lives outside disposable caches. Every operation
/// uses bounded PCM blocks, serialized native reads and cancellable I/O workers.
@MainActor public enum RetimedMedia {
    public static var directory:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("org.lifeeditor/RequiredMedia",isDirectory:true)
    }
    public static func prepare(source:MediaAsset,recipe:DerivedMediaRecipe,directory:URL? = nil,
                               progress:(@MainActor @Sendable (Double)->Void)? = nil)async throws->MediaAsset {
        try recipe.validate(source:source)
        let root=directory ?? Self.directory
        if recipe.outputKind == .video {
            let task=Task{@MainActor in try await VideoRetimedMedia.prepare(source:source,recipe:recipe,directory:root,progress:progress)}
            return try await withTaskCancellationHandler{try await task.value}onCancel:{task.cancel()}
        }
        let task=Task.detached(priority:.userInitiated){
            try Task.checkCancellation()
            let staging=root.appendingPathComponent(".retiming-"+UUID().uuidString,isDirectory:true)
            let final=root.appendingPathComponent("life-retimed-"+UUID().uuidString+".wav")
            try FileManager.default.createDirectory(at:staging,withIntermediateDirectories:true)
            let spool=staging.appendingPathComponent("source.wav"),output=staging.appendingPathComponent("prepared.wav")
            let files=RetimingPCMFiles(spool:spool,output:output)
            return try await withTaskCancellationHandler {
            var committed=false
            do {
                let wanted=recipe.sourceFrameCount
                let sourceAsset=AVURLAsset(url:source.preparedURL ?? source.url)
                guard let track=try await sourceAsset.loadTracks(withMediaType:.audio).first else{throw DerivedMediaError.audioOnly}
                let reader=try AVAssetReader(asset:sourceAsset)
                let pcm=AVAssetReaderAudioMixOutput(audioTracks:[track],audioSettings:[
                    AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,
                    AVLinearPCMBitDepthKey:32,AVLinearPCMIsFloatKey:true,AVLinearPCMIsNonInterleaved:false])
                guard reader.canAdd(pcm) else{throw MediaError.exportUnavailable}
                reader.add(pcm)
                reader.timeRange=CMTimeRange(start:recipe.sourceStart.cmTime,duration:recipe.sourceDuration.cmTime)
                let io=BlockingAssetReader(reader:reader,output:pcm,label:"life.retiming.decode")
                do {
                    try await files.beginSpool()
                    try await withTaskCancellationHandler {
                        try await io.start()
                        while let sample=try await io.next().buffer {
                            try Task.checkCancellation()
                            let written=try await files.append(.init(buffer:sample),sourceStart:recipe.sourceStart.seconds,wanted:wanted)
                            await progress?(min(0.4,0.4*Double(written)/Double(wanted)))
                        }
                        try await io.requireCompleted()
                    }onCancel:{files.cancel();io.cancel()}
                    await io.cancelAndWait()
                }catch{await io.cancelAndWait();throw error}
                try await files.finishSpool(wanted:wanted)
                let outputFrames=try recipe.operation.outputFrameCount(sourceFrames:wanted)
                if recipe.preservesPitch == true,case .speedRamp(let start,let end)=recipe.operation {
                    try await PitchLockedRamp.render(input:spool,output:output,sourceFrames:wanted,startRate:start,endRate:end){value in progress?(0.4+0.59*value)}
                }else{
                try await files.beginOutput()
                var written:Int64=0
                while written<outputFrames {
                    try Task.checkCancellation()
                    let count=Int(min(4096,outputFrames-written))
                    try await files.render(operation:recipe.operation,from:written,count:count,sourceFrames:wanted,outputFrames:outputFrames)
                    written+=Int64(count)
                    await progress?(0.4+0.59*Double(written)/Double(outputFrames))
                }
                }
                await files.close()
                try Task.checkCancellation()
                try FileManager.default.moveItem(at:output,to:final)
                await progress?(1)
                try Task.checkCancellation()
                let result=MediaAsset(url:source.url,kind:.audio,duration:.init(value:outputFrames,timescale:48000),preparedURL:final,derivation:recipe)
                committed=true
                try? FileManager.default.removeItem(at:staging)
                return result
            }catch{
                await files.close()
                try? FileManager.default.removeItem(at:staging)
                if !committed{try? FileManager.default.removeItem(at:final)}
                throw error
            }
            } onCancel:{files.cancel()}
        }
        return try await withTaskCancellationHandler{try await task.value}onCancel:{task.cancel()}
    }
}

/// AVAudioFile objects are confined to one dispatch queue, including finalization.
final class RetimingPCMFiles:@unchecked Sendable {
    private let worker=BlockingIOWorker(label:"life.retiming.pcm")
    private let cancellationLock=NSLock()
    private var cancelled=false
    func cancel(){cancellationLock.withLock{cancelled=true}}
    private func checkCancellation()throws{if cancellationLock.withLock({cancelled}){throw CancellationError()}}
    private let spool:URL
    private let output:URL
    private var spoolWriter:AVAudioFile?
    private var input:AVAudioFile?
    private var outputWriter:AVAudioFile?
    private var written:Int64=0
    private let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    init(spool:URL,output:URL){self.spool=spool;self.output=output}
    func beginSpool()async throws {
        try await worker.run{[self] in spoolWriter=try AVAudioFile(forWriting:spool,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new})}
    }
    private func writeSpool(_ interleaved:[Float],offset:Int,count:Int)throws {
        try checkCancellation()
        guard count>0 else{return}
        let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count))!
        buffer.frameLength=AVAudioFrameCount(count)
        for frame in 0..<count {
            if frame % 4096 == 0{try checkCancellation()}
            let l=interleaved[(offset+frame)*2],r=interleaved[(offset+frame)*2+1]
            guard l.isFinite,r.isFinite else{throw MediaError.exportUnavailable}
            buffer.floatChannelData![0][frame]=l;buffer.floatChannelData![1][frame]=r
        }
        try spoolWriter!.write(from:buffer);written+=Int64(count)
    }
    func append(_ sample:ReaderSample,sourceStart:Double,wanted:Int64)async throws->Int64 {
        try await worker.run{[self] in
            guard let buffer=sample.buffer,let block=CMSampleBufferGetDataBuffer(buffer) else{throw MediaError.exportUnavailable}
            let frames=CMSampleBufferGetNumSamples(buffer)
            guard frames>0,frames<=1_048_576 else{throw MediaError.exportUnavailable}
            var values=[Float](repeating:0,count:frames*2)
            let status=values.withUnsafeMutableBytes{CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:frames*8,destination:$0.baseAddress!)}
            guard status==kCMBlockBufferNoErr else{throw MediaError.exportUnavailable}
            let timestamp=CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            guard timestamp.isFinite,abs(timestamp-sourceStart)<=86400 else{throw MediaError.exportUnavailable}
            let first=Int64(((timestamp-sourceStart)*48000).rounded())
            let gap=min(wanted-written,max(0,first-written))
            var silence=gap
            while silence>0{let count=Int(min(4096,silence));try writeSpool([Float](repeating:0,count:count*2),offset:0,count:count);silence-=Int64(count)}
            let skip=Int(max(0,written-first))
            let count=max(0,min(frames-skip,Int(wanted-written)))
            if count>0{try writeSpool(values,offset:skip,count:count)}
            return written
        }
    }
    func finishSpool(wanted:Int64)async throws {
        try await worker.run{[self] in
            // Real end-of-source may round by one sample; anything larger is not
            // silently padded into apparently valid source material.
            guard wanted-written<=1 else{throw MediaError.invalidRange("Audio source")}
            if written<wanted{try writeSpool([0,0],offset:0,count:1)}
            spoolWriter=nil
            input=try AVAudioFile(forReading:spool)
            guard input!.length==wanted else{throw MediaError.exportUnavailable}
        }
    }
    func beginOutput()async throws {
        try await worker.run{[self] in outputWriter=try AVAudioFile(forWriting:output,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]){_,new in new})}
    }
    func render(operation:AudioRetimingOperation,from:Int64,count:Int,sourceFrames:Int64,outputFrames:Int64)async throws {
        try await worker.run{[self] in
            guard let input,let outputWriter else{throw MediaError.exportUnavailable}
            let firstPosition=operation.sourcePosition(outputFrame:from,sourceFrames:sourceFrames,outputFrames:outputFrames)
            let lastPosition=operation.sourcePosition(outputFrame:from+Int64(count-1),sourceFrames:sourceFrames,outputFrames:outputFrames)
            let first=max(0,Int64(floor(min(firstPosition,lastPosition)))-16)
            let last=min(sourceFrames-1,Int64(ceil(max(firstPosition,lastPosition)))+16)
            let readCount=Int(last-first+1)
            guard readCount>0,readCount<=65536 else{throw MediaError.exportUnavailable}
            input.framePosition=first
            let source=AVAudioPCMBuffer(pcmFormat:input.processingFormat,frameCapacity:AVAudioFrameCount(readCount))!
            try input.read(into:source,frameCount:AVAudioFrameCount(readCount))
            guard source.frameLength==readCount else{throw MediaError.exportUnavailable}
            let result=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count))!
            result.frameLength=AVAudioFrameCount(count)
            for index in 0..<count {
                if index % 128 == 0{try checkCancellation()}
                let position=operation.sourcePosition(outputFrame:from+Int64(index),sourceFrames:sourceFrames,outputFrames:outputFrames)
                switch operation {
                case .reverse:
                    let local=Int(position)-Int(first)
                    result.floatChannelData![0][index]=source.floatChannelData![0][local]
                    result.floatChannelData![1][index]=source.floatChannelData![1][local]
                case .speedRamp(let start,let end):
                    let rate=start+(end-start)*Double(from+Int64(index))/Double(outputFrames)
                    let cutoff=min(1,1/rate),center=Int(floor(position))
                    var left=0.0,right=0.0,weights=0.0
                    // Windowed-sinc resampling supplies an antialias low-pass at
                    // faster rates; fixed 32-tap support keeps memory bounded.
                    for tap in (center-15)...(center+16) where tap>=0 && tap<sourceFrames {
                        let delta=Double(tap)-position
                        guard abs(delta)<16 else{continue}
                        let x=Double.pi*delta*cutoff
                        let sinc=abs(x)<1e-12 ? 1:sin(x)/x
                        let window=0.5+0.5*cos(Double.pi*delta/16)
                        let weight=cutoff*sinc*window,local=tap-Int(first)
                        guard local>=0,local<readCount else{throw MediaError.exportUnavailable}
                        left+=Double(source.floatChannelData![0][local])*weight
                        right+=Double(source.floatChannelData![1][local])*weight
                        weights+=weight
                    }
                    guard abs(weights)>1e-12 else{throw MediaError.exportUnavailable}
                    result.floatChannelData![0][index]=Float(left/weights)
                    result.floatChannelData![1][index]=Float(right/weights)
                }
            }
            try outputWriter.write(from:result)
        }
    }
    func close()async {
        worker.enqueue{[self] in spoolWriter=nil;input=nil;outputWriter=nil}
        await worker.fence()
    }
}
