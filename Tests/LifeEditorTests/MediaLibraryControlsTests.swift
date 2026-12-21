import Foundation
@preconcurrency import AVFoundation
import Testing
import LifeCore
import LifeMedia
@testable import LifeEditor

@MainActor @Test func libraryOrganizationAndPlacementAreUndoableAndProjectScoped() throws {
    let store=EditorStore()
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-controls.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    let original=ProjectDocument(assets:[asset])
    store.replace(original)
    let bin=try #require(store.createLibraryBin("Performance"))
    store.updateLibraryEntry(asset.id){$0.name="Master";$0.binID=bin;$0.isFavorite=true}
    store.setLibraryRange(asset.id,start:.init(value:2,timescale:1),end:.init(value:4,timescale:1))
    let organized=store.document
    #expect(organized.sequence.tracks.isEmpty)
    #expect(try ProjectDocument.decode(organized.encoded())==organized)
    #expect(store.addLibraryAsset(asset.id))
    let clip=try #require(store.selectedClip)
    #expect(clip.name=="Master" && clip.duration == .init(value:2,timescale:1) && clip.sourceStart == .init(value:2,timescale:1))
    store.undo();#expect(store.document==organized)
    store.redo();#expect(store.selectedClip?.id==clip.id)
    store.removeLibraryBin(bin)
    #expect(store.mediaLibrary.entry(for:asset.id).binID==nil && store.mediaLibrary.entry(for:asset.id).isFavorite)
    store.undo();#expect(store.mediaLibrary.entry(for:asset.id).binID==bin)
    let foreign=try #require(MediaLibraryDrag(projectID:UUID(),assetID:asset.id,sourceIn:.zero,sourceOut:asset.duration).string)
    let baseline=store.document
    #expect(!store.dropLibraryMedia(foreign,at:.zero) && store.document==baseline)
}

@MainActor @Test func libraryDropsRejectLockedTracksPlacementAndRecordingAtomically() throws {
    let store=EditorStore()
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-lock.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    let clip=Clip(assetID:asset.id,duration:.init(value:2,timescale:1))
    let track=Track(name:"Music",kind:.audio,clips:[clip])
    let original=ProjectDocument(sequence:.init(tracks:[track]),assets:[asset])
    store.replace(original)
    let payload=try #require(store.libraryDrag(for:asset.id))
    store.previewPlacement(.insertCopies(clipIDs:[clip.id],at:clip.end),title:"Insert")
    #expect(!store.dropLibraryMedia(payload,at:clip.end) && store.document==original)
    store.cancelPlacement();store.switchArmed=true;store.playing=true
    #expect(!store.dropLibraryMedia(payload,at:clip.end) && store.document==original)
    store.playing=false;store.switchArmed=false
    var locked=original;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    #expect(!store.dropLibraryMedia(payload,at:clip.end,trackID:track.id) && store.document==locked)
    #expect(!store.dropLibraryMedia("life.media:broken",at:clip.end) && store.document==locked)
}

@MainActor @Test func libraryUnusedRemovalPreservesOriginalAndUsedAssets() throws {
    let store=EditorStore()
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-unused.wav"),kind:.audio,duration:.init(value:1,timescale:1))
    let initial=ProjectDocument(assets:[asset],library:.init(entries:[.init(assetID:asset.id,isFavorite:true)]))
    store.replace(initial);store.librarySelection=asset.id
    #expect(store.canRemoveLibraryAsset(asset.id))
    store.removeLibraryAsset(asset.id)
    #expect(store.document.assets.isEmpty && store.document.library?.entries.isEmpty == true)
    #expect(store.librarySelection==nil)
    store.undo();#expect(store.document==initial)
    #expect(store.addLibraryAsset(asset.id))
    let used=store.document
    #expect(!store.canRemoveLibraryAsset(asset.id))
    store.removeLibraryAsset(asset.id)
    #expect(store.document==used)
}

@MainActor @Test func libraryDropRevalidatesSourceRangeAndRelink() throws {
    let store=EditorStore()
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-stale.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    store.replace(ProjectDocument(assets:[asset]))
    let wholeSourceDrag=try #require(store.libraryDrag(for:asset.id))
    store.setLibraryRange(asset.id,start:.init(value:1,timescale:1),end:.init(value:3,timescale:1))
    let ranged=store.document
    #expect(throws:MediaLibraryError.staleSource){try store.libraryPlacement(wholeSourceDrag,at:.zero)}
    #expect(!store.dropLibraryMedia(wholeSourceDrag,at:.zero) && store.document==ranged)

    let preRelinkDrag=try #require(store.libraryDrag(for:asset.id))
    var relinked=ranged
    relinked.assets[0].url=URL(fileURLWithPath:"/tmp/library-relinked.wav")
    store.replace(relinked)
    #expect(!store.dropLibraryMedia(preRelinkDrag,at:.zero) && store.document==relinked)
    let fresh=try #require(store.libraryDrag(for:asset.id))
    #expect(store.dropLibraryMedia(fresh,at:.zero))
    #expect(store.selectedClip?.sourceStart == .init(value:1,timescale:1))
    #expect(store.selectedClip?.duration == .init(value:2,timescale:1))
}

@MainActor @Test func libraryRangeAndPlacementCommitTogether() throws {
    let store=EditorStore()
    let second=RationalTime(value:1,timescale:1)
    let asset=MediaAsset(url:URL(fileURLWithPath:"/tmp/library-atomic.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    let clip=Clip(assetID:asset.id,duration:second)
    let track=Track(name:"Music",kind:.audio,clips:[clip])
    let original=ProjectDocument(sequence:.init(tracks:[track]),assets:[asset])
    store.replace(original)
    let end=RationalTime(value:3,timescale:1)
    #expect(!store.addLibraryAsset(asset.id,sourceStart:second,sourceEnd:end,at:.zero,trackID:track.id))
    #expect(store.document==original)
    #expect(store.addLibraryAsset(asset.id,sourceStart:second,sourceEnd:end,at:clip.end,trackID:track.id))
    let added=store.document
    #expect(store.mediaLibrary.range(for:asset).start==second)
    #expect(store.mediaLibrary.range(for:asset).end==end)
    #expect(store.selectedClip?.sourceStart==second)
    store.undo();#expect(store.document==original)
    store.redo();#expect(store.document==added)
}

@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func libraryOnlyImportSavesCollectsAndPlacesRealAudioRange() async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-library-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? FileManager.default.removeItem(at:root)}
    let url=root.appendingPathComponent("Master.wav")
    var wav=Data()
    func text(_ value:String){wav.append(contentsOf:value.utf8)}
    func uint32(_ value:UInt32){withUnsafeBytes(of:value.littleEndian){wav.append(contentsOf:$0)}}
    func uint16(_ value:UInt16){withUnsafeBytes(of:value.littleEndian){wav.append(contentsOf:$0)}}
    text("RIFF");uint32(36+9600);text("WAVEfmt ");uint32(16);uint16(1);uint16(1);uint32(48000);uint32(96000);uint16(2);uint16(16);text("data");uint32(9600)
    for frame in 0..<4800 {
        uint16(frame<480 ? 0 : frame<2400 ? 8192 : 16384)
    }
    try wav.write(to:url)
    let store=EditorStore(),initial=store.document
    try await store.importMediaURLs([url],toTimeline:false)
    let imported=store.document,asset=try #require(imported.assets.first)
    #expect(imported.sequence==initial.sequence && imported.assets.count==1)
    #expect(store.librarySelection==asset.id && store.panel == .media)
    let folder=try #require(store.createLibraryBin("Music"))
    store.updateLibraryEntry(asset.id){$0.binID=folder;$0.isFavorite=true}
    store.setLibraryRange(asset.id,start:.init(value:1,timescale:100),end:.init(value:5,timescale:100))
    let package=root.appendingPathComponent("Saved.lifeedit")
    try ProjectPackage.write(store.document,to:package)
    #expect(try ProjectPackage.read(from:package)==store.document)
    let collected=root.appendingPathComponent("Portable.lifeedit")
    try ProjectPackage.collect(store.document,to:collected)
    try FileManager.default.removeItem(at:url)
    let reopened=try ProjectPackage.read(from:collected)
    #expect(reopened.library==store.document.library && ProjectPackage.missingAssets(in:reopened).isEmpty)
    store.replace(reopened)
    #expect(store.addLibraryAsset(asset.id))
    #expect(store.selectedClip?.sourceStart == .init(value:1,timescale:100))
    #expect(store.selectedClip?.duration == .init(value:4,timescale:100))
    let output=root.appendingPathComponent("Source range.wav")
    try await MediaPipeline().export(.init(document:store.document),to:output,options:.init(format:.wav))
    let exported=try AVAudioFile(forReading:output)
    #expect(exported.length==1920)
    let samples=try #require(AVAudioPCMBuffer(pcmFormat:exported.processingFormat,frameCapacity:1920))
    try exported.read(into:samples)
    let channel=try #require(samples.floatChannelData?[0])
    #expect(abs(channel[0]-0.25)<0.001 && abs(channel[1919]-0.25)<0.001)
    store.undo();#expect(store.document==reopened)
}
