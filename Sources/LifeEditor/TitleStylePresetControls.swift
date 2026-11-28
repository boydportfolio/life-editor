import SwiftUI
import LifeCore

/// Shared by titles and captions; the default inspector gains one small button.
struct TitleStylePresetControls:View {
    @ObservedObject var store:EditorStore
    @State private var expanded=false
    @State private var presets:[TitleStylePreset]=[]
    @State private var search=""
    @State private var name=""
    @State private var message:String?
    @State private var loadFailed=false
    private var filtered:[TitleStylePreset] {
        let query=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return presets.filter{query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)}
    }
    var body:some View {
        Button{expanded=true}label:{Label("Saved styles",systemImage:"star").font(.caption).frame(height:28)}
            .buttonStyle(.plain).help("Save or apply reusable fonts, colors, text backgrounds and spacing")
            .accessibilityLabel("Saved text styles")
            .disabled(store.selectedClip?.title==nil)
            .popover(isPresented:$expanded){popover}
    }
    private var popover:some View {
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Saved Text Styles").font(.headline);Spacer();Button{expanded=false}label:{Image(systemName:"xmark")}.buttonStyle(.plain).accessibilityLabel("Close saved text styles")}
            TextField("Search styles",text:$search).textFieldStyle(.roundedBorder).accessibilityLabel("Search saved text styles")
            if filtered.isEmpty{Text(loadFailed ? "Saved styles are unavailable.":"No saved styles.").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:45)}
            else {
                ScrollView {
                    LazyVStack(spacing:6){
                        ForEach(filtered){preset in
                            HStack {
                                Button{store.applySavedTextStyle(preset)}label:{
                                    HStack{
                                        Text("Aa").font(.custom(preset.style.fontName ?? "Helvetica-Bold",size:20)).frame(width:40)
                                        Text(preset.name).lineLimit(1)
                                        Spacer()
                                    }.padding(7).background(.white.opacity(0.04),in:RoundedRectangle(cornerRadius:5))
                                }.buttonStyle(.plain).accessibilityLabel("Apply text style \(preset.name)")
                                Button{delete(preset)}label:{Image(systemName:"trash").frame(width:24,height:24)}.buttonStyle(.plain).help("Delete saved style").accessibilityLabel("Delete text style \(preset.name)").disabled(loadFailed)
                            }
                        }
                    }
                }.frame(maxHeight:230)
            }
            Divider()
            HStack{
                TextField("New style name",text:$name).textFieldStyle(.roundedBorder).accessibilityLabel("New saved text style name")
                Button("Save",action:save).disabled(loadFailed || store.selectedClip?.title==nil || name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    .help("Save fonts, colors, text backgrounds and spacing; words, position, animation and timing stay with each clip")
            }
            if let message{Text(message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
        }.padding(16).frame(width:340)
            .onAppear{load()}
    }
    private func load(){
        do{presets=try TitleStylePresetStore.read();loadFailed=false;message=nil}
        catch{loadFailed=true;message=error.localizedDescription}
    }
    private func save(){
        guard !loadFailed,let title=store.selectedClip?.title else{return}
        do{let preset=TitleStylePreset(name:name,title:title);let next=presets+[preset];try TitleStylePresetStore.write(next);presets=next;name="";message=nil}
        catch{message=error.localizedDescription}
    }
    private func delete(_ preset:TitleStylePreset){
        guard !loadFailed else{return}
        do{let next=presets.filter{$0.id != preset.id};try TitleStylePresetStore.write(next);presets=next;message=nil}
        catch{message=error.localizedDescription}
    }
}
