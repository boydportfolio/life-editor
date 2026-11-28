import Foundation
@preconcurrency import AVFoundation
import SwiftUI
import AppKit
import Testing
import LifeCore
import LifeMedia
@testable import LifeEditor

private func batchProject(_ name:String="Original edit")->ProjectDocument {
    ProjectDocument(name:name,sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"Title",kind:.title,clips:[.init(duration:.init(value:1,timescale:1),title:.init(text:name))])]))
}
private func batchFolder()throws->URL {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-batch-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);return root
}

@MainActor @Test func batchQueueUsesImmutableSnapshotsSequentialRenderingAndSafeUniqueNames()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    var active=0,maximum=0,names:[String]=[]
    let queue=BatchExportQueue{snapshot,url,options,progress in
        active+=1;maximum=max(maximum,active);defer{active-=1}
        names.append(snapshot.document.name)
        progress(0.5);try await Task.sleep(for:.milliseconds(2))
        try Data(snapshot.document.name.utf8).write(to:url)
    }
    let presetA=ExportPreset(name:"Portrait / HD",options:.init()),presetB=ExportPreset(name:"Portrait : HD",options:.init(format:.wav))
    var project=batchProject()
    let ids=try queue.enqueue(snapshot:.init(document:project),projectName:String(repeating:"🎬",count:100)+"/ project",presets:[presetA,presetB],directory:root)
    project.name="Changed after enqueue"
    await queue.waitUntilIdle()
    #expect(maximum==1 && names==["Original edit","Original edit"])
    #expect(queue.items.count==2 && queue.items.allSatisfy{$0.status == .completed && $0.progress==1})
    #expect(Set(queue.items.map(\.destination)).count==2)
    for item in queue.items {
        #expect(item.destination.lastPathComponent.utf8.count<255)
        #expect(item.destination.deletingLastPathComponent().standardizedFileURL.path==root.standardizedFileURL.path)
        #expect(try String(contentsOf:item.destination,encoding:.utf8)=="Original edit")
    }
    #expect(ids.count==2 && !queue.hasWork)
    let prior=queue.items[0].destination
    try queue.enqueue(snapshot:.init(document:project),projectName:String(repeating:"🎬",count:100)+"/ project",presets:[presetA],directory:root)
    await queue.waitUntilIdle()
    #expect(queue.items.last?.destination != prior)
    #expect(try String(contentsOf:prior,encoding:.utf8)=="Original edit")
}

@MainActor @Test func batchQueueDoesNotOverwriteFileAppearingAfterEnqueueAndContinuesAfterFailure()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    var call=0
    let final=root.appendingPathComponent("Project — First.mp4")
    let queue=BatchExportQueue{_,url,_,_ in
        call+=1
        if call==1{try Data("external file".utf8).write(to:final)}
        try Data("rendered".utf8).write(to:url)
    }
    let presets=[ExportPreset(name:"First",options:.init()),ExportPreset(name:"Second",options:.init())]
    try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Project",presets:presets,directory:root)
    await queue.waitUntilIdle()
    #expect(queue.items[0].status == .failed && queue.items[1].status == .completed)
    #expect(try String(contentsOf:final,encoding:.utf8)=="external file")
    #expect(try String(contentsOf:queue.items[1].destination,encoding:.utf8)=="rendered")
    #expect(try !FileManager.default.contentsOfDirectory(atPath:root.path).contains{$0.hasPrefix(".life-batch-")})
}

@MainActor @Test func batchCancellationWaitsForRendererCleanupAndRejectsNewJobsDuringDrain()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    var entered=false,unwound=false,cleanup:CheckedContinuation<Void,Never>?
    let queue=BatchExportQueue{_,url,_,_ in
        entered=true
        try Data("partial".utf8).write(to:url)
        do{try await Task.sleep(for:.seconds(30))}
        catch{await withCheckedContinuation{cleanup=$0};unwound=true;throw error}
    }
    let preset=ExportPreset(name:"One",options:.init())
    try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Project",presets:[preset,ExportPreset(name:"Two",options:.init())],directory:root)
    for _ in 0..<1000{if entered{break};await Task.yield()}
    #expect(entered)
    let drain=Task{@MainActor in await queue.cancelAllAndWait()}
    for _ in 0..<1000{if queue.isCancelling && cleanup != nil{break};await Task.yield()}
    #expect(throws:BatchExportError.cancelling){try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"New",presets:[preset],directory:root)}
    let complete=try #require(cleanup);complete.resume()
    await drain.value
    #expect(unwound && !queue.hasWork && !queue.isCancelling)
    #expect(queue.items.allSatisfy{$0.status == .cancelled})
    #expect(try FileManager.default.contentsOfDirectory(atPath:root.path).isEmpty)
}

@MainActor @Test func batchQueueValidatesWholeAdmissionAndBoundedPendingBeforeAnyRendering()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    var rendered=0
    let queue=BatchExportQueue{_,url,_,_ in rendered+=1;try Data().write(to:url)}
    let valid=ExportPreset(name:"Valid",options:.init())
    let invalid=ExportPreset(name:"Invalid",options:.init(width:1))
    #expect(throws:(any Error).self){try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Project",presets:[valid,invalid],directory:root)}
    #expect(queue.items.isEmpty && rendered==0)
    #expect(throws:BatchExportError.duplicatePreset){try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Project",presets:[valid,valid],directory:root)}
    #expect(throws:BatchExportError.limit){try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Project",presets:(0..<33).map{ExportPreset(name:"Preset \($0)",options:.init())},directory:root)}
    #expect(queue.items.isEmpty)
    let stem=BatchExportQueue.safeStem("../../\n/:")
    #expect(!stem.hasPrefix(".") && !stem.contains("/") && !stem.contains("\n"))
}


@MainActor @Test(.enabled(if:ProcessInfo.processInfo.environment["LIFE_RUN_MEDIA_INTEGRATION"]=="1"))
func batchDefaultRendererDeliversEachFrozenPresetToNativeMedia()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    let queue=BatchExportQueue()
    let document=batchProject()
    let original=try document.encoded()
    let square=ExportPreset(name:"Square",options:.init(format:.h264,width:64,height:64,videoBitRate:500000))
    let portrait=ExportPreset(name:"Portrait",options:.init(format:.h264,width:100,height:180,frameRate:.init(numerator:24)))
    try queue.enqueue(snapshot:.init(document:document),projectName:"Native",presets:[square,portrait],directory:root)
    await queue.waitUntilIdle()
    #expect(queue.items.allSatisfy{$0.status == .completed})
    #expect(queue.items.count==2)
    for (index,item) in queue.items.enumerated(){
        let asset=AVURLAsset(url:item.destination)
        let image=try await AVAssetImageGenerator(asset:asset).image(at:CMTime(value:1,timescale:2)).image
        #expect(image.width==(index==0 ? 64:100) && image.height==(index==0 ? 64:180))
    }
    #expect(try document.encoded()==original)
    #expect(try !FileManager.default.contentsOfDirectory(atPath:root.path).contains{$0.hasPrefix(".life-batch-")})
}

@MainActor @Test func batchPanelFitsWithoutEditingProjectAndShutdownClosesAdmission()async throws {
    _ = NSApplication.shared
    let store=EditorStore(),queue=BatchExportQueue(),original=store.document
    let view=NSHostingView(rootView:BatchExportSheet(store:store,queue:queue))
    view.frame=NSRect(x:0,y:0,width:620,height:540);view.layoutSubtreeIfNeeded()
    #expect(view.fittingSize.width<=630 && view.fittingSize.height<=550)
    #expect(store.document==original)
    await queue.cancelAllAndWait(keepAdmissionClosed:true)
    #expect(queue.isCancelling)
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    #expect(throws:BatchExportError.cancelling){try queue.enqueue(snapshot:.init(document:batchProject()),projectName:"Quit",presets:[.init(name:"Preset",options:.init())],directory:root)}
}

@MainActor @Test func batchCancelledHistoryStaysBoundedWhileAnActiveRendererIsHeld()async throws {
    let root=try batchFolder();defer{try? FileManager.default.removeItem(at:root)}
    var release:CheckedContinuation<Void,Never>?
    let queue=BatchExportQueue{_,_,_,_ in await withCheckedContinuation{release=$0};try Task.checkCancellation()}
    let snapshot=ProjectSnapshot(document:batchProject())
    try queue.enqueue(snapshot:snapshot,projectName:"Active",presets:[.init(name:"Active",options:.init())],directory:root)
    for _ in 0..<1000{if release != nil{break};await Task.yield()}
    let continuation=try #require(release)
    for round in 0..<20 {
        let ids=try queue.enqueue(snapshot:snapshot,projectName:"Cancelled",presets:(0..<31).map{.init(name:"\(round)-\($0)",options:.init())},directory:root)
        for id in ids{queue.cancel(id)}
        #expect(queue.items.count<=128)
    }
    #expect(queue.items.filter{$0.status == .running}.count==1)
    queue.cancelAll();continuation.resume()
    await queue.waitUntilIdle()
    #expect(!queue.hasWork && queue.items.count<=128)
}
