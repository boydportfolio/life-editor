import SwiftUI
import AppKit
import LifeCore

struct BatchExportSheet:View {
    @ObservedObject var store:EditorStore
    @ObservedObject var queue:BatchExportQueue
    @Environment(\.dismiss) private var dismiss
    @State private var presets:[ExportPreset]=[]
    @State private var selected=Set<UUID>()
    @State private var directory:URL?
    @State private var message:String?
    @State private var loadFailed=false
    init(store:EditorStore,queue:BatchExportQueue = .shared){self.store=store;self.queue=queue}
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack{Text("Batch Export").font(.headline);Spacer();Button("Close"){dismiss()}.keyboardShortcut(.cancelAction)}
            HStack{
                Button("Output Folder…",action:chooseFolder)
                Text(directory?.lastPathComponent ?? "Choose a folder").lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(directory?.path ?? "")
                Spacer()
                Button("Queue Selected",action:enqueue).disabled(store.terminating || queue.isCancelling || loadFailed || selected.isEmpty || directory==nil || store.document.sequence.duration == .zero)
            }
            if presets.isEmpty{Text(loadFailed ? "Saved export presets are unavailable.":"Save an export preset in Export to use batch delivery.").font(.caption).foregroundStyle(.secondary)}
            else{
                ScrollView{
                    VStack(alignment:.leading,spacing:8){
                        ForEach(presets){preset in
                            Toggle(preset.name,isOn:Binding(get:{selected.contains(preset.id)},set:{if $0{selected.insert(preset.id)}else{selected.remove(preset.id)}}))
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(4)
                }.frame(maxHeight:130)
            }
            if let message{Text(message).font(.caption).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
            Divider()
            HStack{Text("Queue").font(.subheadline);Spacer();Button("Clear Finished"){queue.clearFinished()}.disabled(!queue.items.contains{$0.isFinished});Button("Cancel All"){queue.cancelAll()}.disabled(!queue.hasWork)}
            ScrollView{
                LazyVStack(spacing:10){
                    ForEach(queue.items){item in
                        VStack(alignment:.leading,spacing:5){
                            HStack{Text(item.destination.lastPathComponent).lineLimit(1).truncationMode(.middle);Spacer();Text(item.status.rawValue).font(.caption).foregroundStyle(.secondary)
                                if !item.isFinished{Button{queue.cancel(item.id)}label:{Image(systemName:"xmark.circle").frame(width:24,height:24)}.buttonStyle(.plain).help("Cancel this export").accessibilityLabel("Cancel \(item.presetName)")}
                                else if item.status == .completed{Button{NSWorkspace.shared.activateFileViewerSelecting([item.destination])}label:{Image(systemName:"folder").frame(width:24,height:24)}.buttonStyle(.plain).help("Reveal export in Finder").accessibilityLabel("Reveal \(item.presetName)")}
                            }
                            if item.status == .running{ProgressView(value:item.progress).accessibilityLabel("Export \(item.presetName)")}
                            if let message=item.message{Text(message).font(.caption).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)}
                        }.padding(9).background(.white.opacity(0.04),in:RoundedRectangle(cornerRadius:6))
                    }
                    if queue.items.isEmpty{Image(systemName:"tray").font(.title).foregroundStyle(.secondary).padding(24).accessibilityLabel("Export queue is empty")}
                }
            }.frame(maxHeight:.infinity)
            Text("Queued exports keep their original edit and settings. Closing this panel keeps them running.").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width:620,height:540)
            .onAppear{do{presets=try ExportPresetStore.read();loadFailed=false}catch{loadFailed=true;message=error.localizedDescription}}
    }
    private func chooseFolder(){
        let picker=NSOpenPanel();picker.canChooseFiles=false;picker.canChooseDirectories=true;picker.canCreateDirectories=true;picker.allowsMultipleSelection=false
        if picker.runModal() == .OK{directory=picker.url}
    }
    private func enqueue(){
        guard !store.terminating else{return}
        guard let directory else{return}
        do{
            try queue.enqueue(snapshot:.init(document:store.document),projectName:store.projectDisplayName,presets:presets.filter{selected.contains($0.id)},directory:directory)
            message=nil
        }catch{message=error.localizedDescription}
    }
}
