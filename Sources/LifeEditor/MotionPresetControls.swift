import SwiftUI
import LifeCore

struct MotionPresetControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    @State private var presets:[MotionPreset]=[]
    @State private var search=""
    @State private var name=""
    @State private var message:String?
    @State private var loadFailed=false
    private var filtered:[MotionPreset]{presets.filter{search.isEmpty || $0.name.localizedStandardContains(search)}}
    var body:some View {
        Button{expanded=true}label:{Image(systemName:"star").frame(width:26,height:30)}
            .buttonStyle(.plain).help("Save or apply reusable transform motion").accessibilityLabel("Saved motion presets")
            .popover(isPresented:$expanded){
                VStack(alignment:.leading,spacing:12){
                    HStack{Text("Saved Motion").font(.headline);Spacer();Button{expanded=false}label:{Image(systemName:"xmark")}.buttonStyle(.plain).accessibilityLabel("Close saved motion")}
                    TextField("Search motion",text:$search).textFieldStyle(.roundedBorder).accessibilityLabel("Search saved motion presets")
                    if filtered.isEmpty{Text(loadFailed ? "Saved motion is unavailable.":"No saved motion.").font(.caption).foregroundStyle(.secondary)}
                    ScrollView{LazyVStack(spacing:6){
                        ForEach(filtered){preset in
                            HStack{
                                Button{
                                    if store.applySavedMotionPreset(preset,context:store.motionPresetApplicationContext){message=nil}
                                    else{message=store.error}
                                }label:{
                                    HStack{Image(systemName:"move.3d");Text(preset.name).lineLimit(1);Spacer();Text(String(format:"%.2f s",preset.keys.last?.time.seconds ?? 0)).font(.caption).monospacedDigit().foregroundStyle(.secondary)}.padding(7).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Apply motion \(preset.name) at playhead")
                                    .disabled(store.motionPresetApplicationContext==nil).help("Merge at the playhead; matching key times are replaced. The complete motion must fit inside the clip.")
                                Button{delete(preset)}label:{Image(systemName:"trash").frame(width:24,height:24)}.buttonStyle(.plain).disabled(loadFailed).accessibilityLabel("Delete motion \(preset.name)")
                            }
                        }
                    }}.frame(maxHeight:220)
                    Divider()
                    HStack{
                        TextField("New motion name",text:$name).textFieldStyle(.roundedBorder).accessibilityLabel("New motion preset name")
                        Button("Save",action:save).disabled(loadFailed || store.visibleVisualKeys.isEmpty || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                            .help("Save all visible transform keys, beginning at the first visible key; hidden trimmed keys are excluded")
                    }
                    if let message{Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                }.padding(16).frame(width:360).onAppear{load()}
            }
    }
    private func load(){
        do{presets=try MotionPresetStore.read();loadFailed=false;message=nil}
        catch{loadFailed=true;message=error.localizedDescription}
    }
    private func save(){
        guard !loadFailed,let clip=store.selectedClip else{return}
        do{let preset=try MotionPreset(name:name,clip:clip);let next=presets+[preset];try MotionPresetStore.write(next);presets=next;name="";message=nil}
        catch{message=error.localizedDescription}
    }
    private func delete(_ preset:MotionPreset){
        guard !loadFailed else{return}
        do{let next=presets.filter{$0.id != preset.id};try MotionPresetStore.write(next);presets=next;message=nil}
        catch{message=error.localizedDescription}
    }
}
