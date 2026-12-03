import Foundation
import Testing
import AppKit
import CoreImage
@preconcurrency import AVFoundation
import LifeCore
import LifeMedia
@testable import LifeEditor

private func motionPresetSource() -> Clip {
    Clip(duration:.init(value:4,timescale:1),title:.init(text:"Private source words"),visualAnimation:.init(keyframes:[
        .init(time:.init(value:1,timescale:1),visual:.init(x:0.1)),
        .init(time:.init(value:5,timescale:1),visual:.init(x:0.25,scaleX:0.7,rotationDegrees:20,cropLeft:0.1),interpolation:.eased),
        .init(time:.init(value:7,timescale:1),visual:.init(x:0.75,scaleX:0.9,rotationDegrees:70,cropRight:0.2),interpolation:.hold),
        .init(time:.init(value:13,timescale:1),visual:.init(x:0.9))
    ],evaluationOffset:.init(value:3,timescale:1),timeScale:.init(value:2,timescale:1)))
}

@Test func motionPresetCapturesVisibleLocalKeysAndMergesIntoTargetClockWithoutChangingContent()throws {
    let source=motionPresetSource(),preset=try MotionPreset(name:"  Move and crop  ",clip:source)
    #expect(preset.name=="Move and crop")
    #expect(preset.keys.map(\.time)==[.zero,.init(value:1,timescale:1)])
    #expect(preset.keys.map(\.interpolation)==[.eased,.hold])
    #expect(Set(preset.keys.map(\.id)).isDisjoint(with:source.visualAnimation!.keyframes.map(\.id)))
    #expect(preset.keys[0].rotationDegrees==20 && preset.keys[1].cropRight==0.2)
    let existing=VisualAnimation(keyframes:[
        .init(time:.zero,visual:.init(x:0.1)),
        .init(time:.init(value:12,timescale:1),visual:.init(x:0.2)),
        .init(time:.init(value:15,timescale:1),visual:.init(x:0.9))
    ],evaluationOffset:.init(value:9,timescale:1),timeScale:.init(value:3,timescale:2))
    let target=Clip(name:"Target",start:.init(value:5,timescale:1),duration:.init(value:6,timescale:1),
        opacity:.init(baseValue:0.7),title:.init(text:"Keep target words",animation:.init(kind:.bounce)),
        effects:[NativeEffectRegistry.make("life.adjust.saturation")],visual:.init(flipHorizontal:true,flipVertical:true),visualAnimation:existing)
    let result=try preset.applying(to:target,at:.init(value:2,timescale:1))
    let animation=try #require(result.visualAnimation)
    #expect(animation.keyframes.count==4)
    #expect(animation.evaluationOffset==existing.evaluationOffset && animation.timeScale==existing.timeScale)
    #expect(animation.keyframes.first==existing.keyframes.first && animation.keyframes.last==existing.keyframes.last)
    let inserted=animation.keyframes.filter{$0.time >= .init(value:12,timescale:1) && $0.time < .init(value:15,timescale:1)}
    #expect(inserted.count==2)
    #expect(Set(inserted.map(\.id)).isDisjoint(with:existing.keyframes.map(\.id)))
    #expect(Set(inserted.map(\.id)).isDisjoint(with:preset.keys.map(\.id)))
    for (local,key) in zip([RationalTime(value:2,timescale:1),.init(value:3,timescale:1)],preset.keys) {
        let visual=result.visualTransform(at:local)
        #expect(visual.x==key.x && visual.rotationDegrees==key.rotationDegrees)
        #expect(visual.flipHorizontal && visual.flipVertical)
    }
    var untouched=result;untouched.visualAnimation=target.visualAnimation
    #expect(untouched==target)
    #expect(throws:MotionPresetError.self){try preset.applying(to:target,at:.init(value:11,timescale:2))}
}

@MainActor @Test func motionPresetApplicationUndoesAndRejectsLockedStalePendingAndUnsupportedTargets()throws {
    let preset=try MotionPreset(name:"Move",clip:motionPresetSource()),store=EditorStore()
    let clip=Clip(start:.init(value:2,timescale:1),duration:.init(value:4,timescale:1),title:.init(text:"Target"))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    store.replace(original);store.selection=clip.id;store.playheadTime = .init(value:3,timescale:1)
    let context=try #require(store.motionPresetApplicationContext)
    #expect(store.applySavedMotionPreset(preset,context:context))
    let changed=store.document
    #expect(try ProjectDocument.decode(changed.encoded())==changed)
    store.undo();#expect(store.document==original)
    store.redo();#expect(store.document==changed)
    #expect(!store.applySavedMotionPreset(preset,context:context));#expect(store.document==changed)
    store.undo();store.playheadTime = .init(value:4,timescale:1)
    #expect(!store.applySavedMotionPreset(preset,context:context));#expect(store.document==original)
    store.playheadTime = context.local+clip.start;store.selection=nil
    #expect(!store.applySavedMotionPreset(preset,context:context));#expect(store.document==original)
    store.selection=clip.id
    store.previewPlacement(.insertCopies(clipIDs:[clip.id],at:clip.end),title:"Insert")
    #expect(store.placementProposal != nil)
    #expect(!store.applySavedMotionPreset(preset));#expect(store.document==original)
    store.cancelPlacement()
    store.terminating=true;#expect(!store.applySavedMotionPreset(preset));store.terminating=false
    store.playing=true;store.switchArmed=true
    #expect(!store.applySavedMotionPreset(preset));#expect(store.document==original)
    store.playing=false;store.switchArmed=false
    var locked=original;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    #expect(!store.applySavedMotionPreset(preset));#expect(store.document==locked)
    var audio=original;audio.sequence.tracks[0].kind = .audio;audio.sequence.tracks[0].clips[0].title=nil
    let asset=MediaAsset(url:URL(fileURLWithPath:"/motion-preset-audio.wav"),kind:.audio,duration:.init(value:10,timescale:1))
    audio.assets=[asset];audio.sequence.tracks[0].clips[0].assetID=asset.id
    store.replace(audio)
    #expect(!store.applySavedMotionPreset(preset));#expect(store.document==audio)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func motionPresetSavedReopenedMotionMatchesDecodedExport()async throws {
    _=NSApplication.shared
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-motion-preset-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let source=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Source"),visualAnimation:.init(keyframes:[
        .init(time:.zero,visual:.init(x:0.25,scaleX:0.65,scaleY:0.65),interpolation:.eased),
        .init(time:.init(value:2,timescale:1),visual:.init(x:0.75,scaleX:0.65,scaleY:0.65))]))
    let preset=try MotionPreset(name:"Slide across",clip:source)
    let suite="life-motion-render-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    try MotionPresetStore.write([preset],in:defaults)
    let restored=try #require(MotionPresetStore.read(in:defaults).first)
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"MOVE",fontSize:36)),store=EditorStore()
    store.replace(.init(sequence:.init(settings:.init(width:160,height:160),tracks:[.init(name:"Title",kind:.title,clips:[clip])])))
    store.selection=clip.id
    #expect(store.applySavedMotionPreset(restored))
    let package=root.appendingPathComponent("SavedMotion.lifeedit")
    try ProjectPackage.write(store.document,to:package)
    let reopened=try ProjectPackage.read(from:package)
    #expect(reopened==store.document)
    let pipeline=MediaPipeline(),snapshot=ProjectSnapshot(document:reopened),prepared=try await pipeline.prepare(.init(document:reopened))
    let live=AVAssetImageGenerator(asset:prepared.playerItem.asset);live.videoComposition=prepared.playerItem.videoComposition
    live.requestedTimeToleranceBefore = .zero;live.requestedTimeToleranceAfter = .zero
    let output=root.appendingPathComponent("motion.mov")
    try await pipeline.export(snapshot,to:output,options:.init(format:.proRes))
    let decoded=AVAssetImageGenerator(asset:AVURLAsset(url:output))
    decoded.requestedTimeToleranceBefore = .zero;decoded.requestedTimeToleranceAfter = .zero
    let context=CIContext(),bounds=CGRect(x:0,y:0,width:160,height:160)
    func pixels(_ image:CGImage)->[UInt8]{
        var bytes=[UInt8](repeating:0,count:160*160*4)
        context.render(CIImage(cgImage:image),toBitmap:&bytes,rowBytes:640,bounds:bounds,format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
        return bytes
    }
    var centers:[Double]=[]
    for time in [CMTime(value:1,timescale:2),CMTime(value:3,timescale:2)] {
        let preview=pixels(try await live.image(at:time).image),exported=pixels(try await decoded.image(at:time).image)
        let difference=zip(preview,exported).reduce(0.0){$0+Double(abs(Int($1.0)-Int($1.1)))}/Double(preview.count)
        #expect(difference<5)
        var total=0.0,weighted=0.0
        for pixel in 0..<(160*160){let value=Double(exported[pixel*4])+Double(exported[pixel*4+1])+Double(exported[pixel*4+2]);total+=value;weighted+=Double(pixel%160)*value}
        #expect(total>1000)
        centers.append(weighted/max(1,total))
    }
    #expect(centers[1]>centers[0]+30)
}

@Test func motionPresetStoreBoundsNamesKeysAndBytesAndProtectsUnreadableFutureData()throws {
    let suite="life-motion-presets-\(UUID())",defaults=try #require(UserDefaults(suiteName:suite))
    defer{defaults.removePersistentDomain(forName:suite)}
    let preset=try MotionPreset(name:"Move",clip:motionPresetSource())
    try MotionPresetStore.write([preset],in:defaults)
    #expect(try MotionPresetStore.read(in:defaults)==[preset])
    let saved=try #require(defaults.data(forKey:MotionPresetStore.key))
    #expect(!String(decoding:saved,as:UTF8.self).contains("Private source words"))
    var badName=preset;badName.name="bad\nname"
    var badKeys=preset;badKeys.keys[0].scaleX = .nan
    var badCrop=preset;badCrop.keys[0].cropLeft=1
    var shifted=preset;shifted.keys[0].time = .init(value:1,timescale:2)
    var repeated=preset;repeated.keys[1].id=repeated.keys[0].id
    for bad in [badName,badKeys,badCrop,shifted,repeated] {
        #expect(throws:MotionPresetError.self){try MotionPresetStore.write([bad],in:defaults)}
        #expect(defaults.data(forKey:MotionPresetStore.key)==saved)
    }
    var duplicate=preset;duplicate.id=UUID();duplicate.name="MOVE"
    #expect(throws:MotionPresetError.self){try MotionPresetStore.write([preset,duplicate],in:defaults)}
    let many=(0...100).map{index->MotionPreset in var p=preset;p.id=UUID();p.name="Preset \(index)";return p}
    #expect(throws:MotionPresetError.self){try MotionPresetStore.write(many,in:defaults)}
    var large=preset
    large.keys=(0..<1000).map{.init(time:.init(value:Int64($0),timescale:1),visual:.init())}
    let oversized=(0..<8).map{index->MotionPreset in var p=large;p.id=UUID();p.name="Large \(index)";return p}
    #expect(throws:MotionPresetError.self){try MotionPresetStore.write(oversized,in:defaults)}
    #expect(defaults.data(forKey:MotionPresetStore.key)==saved)
    for data in [Data("not JSON".utf8),Data(repeating:0,count:MotionPresetStore.maximumBytes+1),Data(#"{"version":99,"presets":[]}"#.utf8)] {
        defaults.set(data,forKey:MotionPresetStore.key)
        #expect(throws:MotionPresetError.self){try MotionPresetStore.read(in:defaults)}
        #expect(throws:MotionPresetError.self){try MotionPresetStore.write([],in:defaults)}
        #expect(defaults.data(forKey:MotionPresetStore.key)==data)
    }
    defaults.set("unexpected type",forKey:MotionPresetStore.key)
    #expect(throws:MotionPresetError.self){try MotionPresetStore.write([],in:defaults)}
    #expect(defaults.string(forKey:MotionPresetStore.key)=="unexpected type")
}
