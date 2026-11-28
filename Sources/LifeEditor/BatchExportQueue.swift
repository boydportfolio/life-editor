import Foundation
import Combine
import LifeCore
import LifeMedia

struct BatchExportItem:Identifiable {
    enum Status:String {case queued="Queued",running="Exporting",completed="Completed",failed="Failed",cancelled="Cancelled"}
    let id:UUID
    let projectName:String
    let presetName:String
    let destination:URL
    let snapshot:ProjectSnapshot
    let options:ExportOptions
    var status:Status = .queued
    var progress=0.0
    var message:String?
    var isFinished:Bool{status == .completed || status == .failed || status == .cancelled}
}

enum BatchExportError:Error,LocalizedError,Equatable {
    case empty,limit,directory,duplicatePreset,cancelling
    var errorDescription:String? {
        switch self {
        case .cancelling:"Wait for export cancellation to finish before queueing more jobs."
        case .empty:"Select at least one saved export preset and a project with content."
        case .limit:"Queue up to 32 unfinished exports at a time."
        case .directory:"Choose an existing local output folder."
        case .duplicatePreset:"Select each export preset once."
        }
    }
}

/// Session-local delivery queue. Each job owns a frozen project/options snapshot.
/// There is one renderer task; cancellation waits for that task's native cleanup.
@MainActor final class BatchExportQueue:ObservableObject {
    typealias Renderer = @MainActor (ProjectSnapshot,URL,ExportOptions,@escaping @MainActor @Sendable (Double)->Void)async throws->Void
    static let shared=BatchExportQueue()
    @Published private(set) var items:[BatchExportItem]=[]
    @Published private(set) var isCancelling=false
    private let renderer:Renderer
    private var active:Task<Void,Never>?
    private var activeID:UUID?
    private var cancelling=Set<UUID>()
    private var admissionClosed=false
    var hasWork:Bool{active != nil || items.contains{$0.status == .queued || $0.status == .running}}
    init(renderer:@escaping Renderer = {snapshot,url,options,progress in
        try await MediaPipeline().export(snapshot,to:url,options:options,progress:progress)
    }){self.renderer=renderer}

    @discardableResult func enqueue(snapshot:ProjectSnapshot,projectName:String,presets:[ExportPreset],directory:URL)throws->[UUID] {
        guard !isCancelling else{throw BatchExportError.cancelling}
        try snapshot.document.validate()
        guard !presets.isEmpty,snapshot.document.sequence.duration > .zero else{throw BatchExportError.empty}
        guard presets.count<=32,items.filter({!$0.isFinished}).count+presets.count<=32 else{throw BatchExportError.limit}
        guard Set(presets.map(\.id)).count==presets.count else{throw BatchExportError.duplicatePreset}
        var isDirectory:ObjCBool=false
        guard directory.isFileURL,FileManager.default.fileExists(atPath:directory.path,isDirectory:&isDirectory),isDirectory.boolValue else{throw BatchExportError.directory}
        var reserved=Set(items.map{Self.reservationKey($0.destination)})
        var additions:[BatchExportItem]=[]
        for preset in presets {
            try preset.validate()
            let options=try preset.options()
            // Validate resolved project dimensions too, before admitting the batch.
            let width=options.width ?? snapshot.document.sequence.settings.width
            let height=options.height ?? snapshot.document.sequence.settings.height
            if options.format.hasVideo{try VideoConfiguration.dimensions(width:width,height:height,forExport:true)}
            let base=Self.safeStem(projectName+" — "+preset.name)
            var suffix=1,destination=directory.appendingPathComponent(base).appendingPathExtension(options.format.fileExtension)
            while reserved.contains(Self.reservationKey(destination)) || FileManager.default.fileExists(atPath:destination.path) {
                suffix+=1
                destination=directory.appendingPathComponent(base+"-"+String(suffix)).appendingPathExtension(options.format.fileExtension)
            }
            reserved.insert(Self.reservationKey(destination))
            additions.append(.init(id:UUID(),projectName:projectName,presetName:preset.name,destination:destination,snapshot:snapshot,options:options))
        }
        items.append(contentsOf:additions)
        pruneHistory()
        startNext()
        return additions.map(\.id)
    }
    func cancel(_ id:UUID){
        guard let index=items.firstIndex(where:{$0.id==id}),!items[index].isFinished else{return}
        if activeID==id{cancelling.insert(id);active?.cancel()}
        else{items[index].status = .cancelled;items[index].message=nil;pruneHistory()}
    }
    func cancelAll(){
        for id in items.filter({!$0.isFinished}).map(\.id){cancel(id)}
    }
    func cancelAllAndWait(keepAdmissionClosed:Bool=false)async {
        if keepAdmissionClosed{admissionClosed=true}
        isCancelling=true
        defer{if !admissionClosed{isCancelling=false}}
        cancelAll()
        // Retain the current task. Its finalizer clears active before this await
        // returns and all queued entries have already been marked cancelled.
        let task=active
        await task?.value
    }
    func waitUntilIdle()async {
        while let task=active{await task.value}
    }
    func clearFinished(){items.removeAll{$0.isFinished}}
    private func startNext(){
        guard active==nil,let next=items.first(where:{$0.status == .queued}) else{return}
        activeID=next.id
        set(next.id){$0.status = .running;$0.progress=0}
        active=Task{@MainActor in
            let staging=next.destination.deletingLastPathComponent().appendingPathComponent(".life-batch-"+UUID().uuidString).appendingPathExtension(next.options.format.fileExtension)
            defer{
                try? FileManager.default.removeItem(at:staging)
                cancelling.remove(next.id);active=nil;activeID=nil
                pruneHistory();startNext()
            }
            do {
                try Task.checkCancellation()
                try await renderer(next.snapshot,staging,next.options){[weak self] value in
                    guard value.isFinite else{return}
                    self?.set(next.id){if $0.status == .running{$0.progress=max($0.progress,min(0.99,max(0,value)))}}
                }
                try Task.checkCancellation()
                guard !cancelling.contains(next.id) else{throw CancellationError()}
                // Never replace. A file that appears after enqueue stays intact.
                try FileManager.default.moveItem(at:staging,to:next.destination)
                set(next.id){$0.status = .completed;$0.progress=1;$0.message=nil}
            }catch {
                if Task.isCancelled || cancelling.contains(next.id) || error is CancellationError {
                    set(next.id){$0.status = .cancelled;$0.message=nil}
                }else{set(next.id){$0.status = .failed;$0.message=error.localizedDescription}}
            }
        }
    }
    private func pruneHistory(){
        var excess=max(0,items.count-128)
        items.removeAll{item in if excess>0 && item.isFinished{excess-=1;return true};return false}
    }
    private func set(_ id:UUID,_ update:(inout BatchExportItem)->Void){
        guard let index=items.firstIndex(where:{$0.id==id}) else{return};update(&items[index])
    }
    static func safeStem(_ raw:String)->String {
        let invalid=CharacterSet(charactersIn:"/\\:").union(.controlCharacters)
        var result=""
        for character in raw {
            let replacement=character.unicodeScalars.contains(where:{invalid.contains($0)}) ? "-":String(character)
            guard result.utf8.count+replacement.utf8.count<=180 else{break}
            result+=replacement
        }
        result=result.trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:".")))
        return result.isEmpty ? "Export":result
    }
    private static func reservationKey(_ url:URL)->String {
        url.standardizedFileURL.resolvingSymlinksInPath().path.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))
    }
}
