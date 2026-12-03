import Testing
import AppKit
import CoreImage
@preconcurrency import AVFoundation
import LifeCore
import LifeMedia
@testable import LifeEditor

@MainActor @Test func missingFontRepairUpdatesMatchingEditableTitlesAndCaptionsAtomically()throws {
    let missing="LifeEditor-Unavailable-"+UUID().uuidString,other="LifeEditor-Other-"+UUID().uuidString
    let duration=RationalTime(value:2,timescale:1)
    let title=Clip(duration:duration,title:.init(text:"Keep my title",fontSize:48,
        style:.init(fontName:missing,background:.black,typography:.init(alignment:.left,letterSpacing:3,lineSpacing:8)),
        animation:.init(kind:.slide),wordTiming:.init(text:"Keep my title")))
    var caption=CaptionCue(start:.init(value:1,timescale:4),duration:duration,text:"Preserve caption words").clip
    caption.title?.style = .init(fontName:missing)
    caption.title?.wordTiming = .init(text:"Preserve caption words")
    caption.effects=[NativeEffectRegistry.make("life.adjust.saturation")]
    caption.opacity = .init(points:[.init(time:.zero,value:0.5)])
    var locked=caption;locked.id=UUID()
    let unrelated=Clip(duration:duration,title:.init(text:"Other font",style:.init(fontName:other)))
    let available=Clip(start:duration,duration:duration,title:.init(text:"Installed",style:.init(fontName:"Helvetica-Bold")))
    let original=ProjectDocument(sequence:.init(tracks:[
        .init(name:"Titles",kind:.title,clips:[title,available]),
        .init(name:"Captions",kind:.caption,clips:[caption],isHidden:true),
        .init(name:"Locked",kind:.caption,clips:[locked],isLocked:true),
        .init(name:"Other",kind:.title,clips:[unrelated])]))
    let store=EditorStore();store.replace(original);store.selection=title.id
    let catalog=InstalledTitleFonts.shared
    let entry=try #require(store.missingTitleFonts(catalog:catalog).first{$0.name==missing})
    #expect(entry.editableCount==2 && entry.lockedCount==1)
    #expect(store.missingTitleFonts().count==2)
    #expect(!store.replaceMissingTitleFont(missing,with:"NotInstalled-LifeEditor"))
    #expect(!store.replaceMissingTitleFont("Helvetica-Bold",with:"Georgia"))
    #expect(store.document==original)
    #expect(store.replaceMissingTitleFont(missing,with:"Georgia"))
    var expected=original
    expected.sequence.tracks[0].clips[0].title?.style?.fontName="Georgia"
    expected.sequence.tracks[1].clips[0].title?.style?.fontName="Georgia"
    #expect(store.document==expected)
    #expect(store.selection==title.id)
    let remaining=try #require(store.missingTitleFonts().first{$0.name==missing})
    #expect(remaining.editableCount==0 && remaining.lockedCount==1)
    #expect(!store.replaceMissingTitleFont(missing,with:"Georgia"))
    store.undo();#expect(store.document==original)
    store.redo();#expect(store.document==expected)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("missing-fonts-"+UUID().uuidString)
    defer{try? FileManager.default.removeItem(at:root)}
    try ProjectPackage.write(expected,to:root)
    #expect(try ProjectPackage.read(from:root)==expected)
}

@MainActor @Test func missingFontRepairRespectsQuitGuard()throws {
    let missing="LifeEditor-Unavailable-"+UUID().uuidString
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Guarded",style:.init(fontName:missing)))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    let store=EditorStore();store.replace(original)
    store.terminating=true
    #expect(!store.replaceMissingTitleFont(missing,with:"Georgia"))
    #expect(store.document==original)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func missingFontRepairSurvivesPackageAndMatchesDecodedPreviewExport()async throws {
    _ = NSApplication.shared
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-font-repair-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let missing="LifeEditor-Unavailable-"+UUID().uuidString
    let title=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Title Aa 123",fontSize:28,style:.init(fontName:missing)))
    var caption=CaptionCue(start:.init(value:1,timescale:1),duration:.init(value:1,timescale:1),text:"Caption Bb 456").clip
    caption.title?.style = .init(fontName:missing)
    caption.title?.fontSize=28
    let store=EditorStore()
    store.replace(.init(sequence:.init(settings:.init(width:320,height:180),tracks:[
        .init(name:"Titles",kind:.title,clips:[title]),.init(name:"Captions",kind:.caption,clips:[caption])])))
    #expect(store.replaceMissingTitleFont(missing,with:"Georgia-Bold"))
    #expect(store.missingTitleFonts().isEmpty)
    let package=root.appendingPathComponent("Repair.lifeedit")
    try ProjectPackage.write(store.document,to:package)
    let reopened=try ProjectPackage.read(from:package)
    #expect(reopened==store.document)
    let pipeline=MediaPipeline(),snapshot=ProjectSnapshot(document:reopened)
    let prepared=try await pipeline.prepare(snapshot)
    let preview=AVAssetImageGenerator(asset:prepared.playerItem.asset)
    preview.videoComposition=prepared.playerItem.videoComposition
    preview.requestedTimeToleranceBefore = .zero;preview.requestedTimeToleranceAfter = .zero
    let output=root.appendingPathComponent("Repair.mov")
    try await pipeline.export(snapshot,to:output,options:.init(format:.proRes))
    let decoded=AVAssetImageGenerator(asset:AVURLAsset(url:output))
    decoded.requestedTimeToleranceBefore = .zero;decoded.requestedTimeToleranceAfter = .zero
    let context=CIContext(),bounds=CGRect(x:0,y:0,width:320,height:180)
    func pixels(_ image:CGImage)->[UInt8]{
        var bytes=[UInt8](repeating:0,count:320*180*4)
        context.render(CIImage(cgImage:image),toBitmap:&bytes,rowBytes:320*4,bounds:bounds,format:.RGBA8,colorSpace:CGColorSpace(name:CGColorSpace.sRGB))
        return bytes
    }
    for time in [CMTime(value:1,timescale:2),CMTime(value:3,timescale:2)] {
        let before=pixels(try await preview.image(at:time).image),after=pixels(try await decoded.image(at:time).image)
        let difference=zip(before,after).reduce(0.0){$0+Double(abs(Int($1.0)-Int($1.1)))}/Double(before.count)
        #expect(difference<4)
        #expect(stride(from:0,to:before.count,by:4).contains{before[$0]>32 || before[$0+1]>32 || before[$0+2]>32})
    }
}
