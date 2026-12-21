import SwiftUI
import AVKit
import LifeCore
import LifeMedia

struct MediaLibraryView:View {
    @ObservedObject var store:EditorStore
    @AppStorage("mediaLibraryGrid") private var grid=true
    @AppStorage("mediaLibrarySort") private var sort="name"
    @State private var search=""
    @State private var kind="all"
    @State private var folder="all"
    @State private var creatingBin=false
    @State private var binName=""
    @State private var editingBinID:UUID?
    private var assets:[MediaAsset] {
        store.document.assets.filter { asset in
            let entry=store.mediaLibrary.entry(for:asset.id)
            let matchesFolder=folder=="all" || (folder=="favorites" && entry.isFavorite) || (folder=="unfiled" && entry.binID==nil) || entry.binID?.uuidString==folder
            return matchesFolder && (kind=="all" || asset.kind.rawValue==kind) && (search.isEmpty || store.mediaLibrary.displayName(for:asset).localizedStandardContains(search) || asset.url.lastPathComponent.localizedStandardContains(search))
        }.sorted { left,right in
            switch sort {
            case "duration": return left.duration == right.duration ? name(left)<name(right):left.duration<right.duration
            case "kind": return left.kind == right.kind ? name(left)<name(right):left.kind.rawValue<right.kind.rawValue
            case "import": return false
            default:return name(left).localizedStandardCompare(name(right)) == .orderedAscending
            }
        }
    }
    private func name(_ asset:MediaAsset)->String {store.mediaLibrary.displayName(for:asset)}
    private var selected:MediaAsset? {store.document.assets.first{$0.id==store.librarySelection}}
    var body:some View {
        VStack(spacing:10) {
            HStack {
                TextField("Search media",text:$search).textFieldStyle(.roundedBorder).accessibilityLabel("Search project media")
                Button(action:store.importMediaToLibrary){Image(systemName:"plus").frame(width:26,height:26)}.help("Import into library").accessibilityLabel("Import into library").disabled(store.busy || !store.libraryEditingAllowed)
            }
            HStack(spacing:6) {
                Menu {
                    Button("All Media"){folder="all"}
                    Button("Favorites"){folder="favorites"}
                    Button("Unfiled"){folder="unfiled"}
                    Divider()
                    ForEach(store.mediaLibrary.bins){bin in
                        Button(bin.name){folder=bin.id.uuidString}
                    }
                    Divider()
                    Button("New Folder…"){editingBinID=nil;binName="";creatingBin=true}
                    if let id=UUID(uuidString:folder) {
                        Button("Rename Folder…"){editingBinID=id;binName=folderTitle;creatingBin=true}
                        Button("Delete Folder",role:.destructive){store.removeLibraryBin(id);folder="all"}
                    }
                } label:{Label(folderTitle,systemImage:folder=="favorites" ? "star":"folder").lineLimit(1)}
                .accessibilityLabel("Media folder")
                .popover(isPresented:$creatingBin){
                    VStack(spacing:12){TextField("Folder name",text:$binName).textFieldStyle(.roundedBorder).onSubmit(createBin)
                        HStack{Button("Cancel"){creatingBin=false};Spacer();Button(editingBinID==nil ? "Create":"Rename",action:createBin).disabled(binName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
                    }.padding(14).frame(width:240)
                }
                Spacer(minLength:0)
                Menu {
                    Picker("Kind",selection:$kind){Text("All").tag("all");Text("Video").tag("video");Text("Audio").tag("audio");Text("Images").tag("image")}
                    Picker("Sort",selection:$sort){Text("Name").tag("name");Text("Duration").tag("duration");Text("Kind").tag("kind");Text("Import Order").tag("import")}
                } label:{Image(systemName:"line.3.horizontal.decrease").frame(width:24,height:24)}.help("Filter and sort media").accessibilityLabel("Filter and sort media")
                Button{grid.toggle()}label:{Image(systemName:grid ? "list.bullet":"square.grid.2x2").frame(width:24,height:24)}.help(grid ? "List view":"Thumbnail view").accessibilityLabel(grid ? "Show media list":"Show media thumbnails")
            }
            ScrollView {
                if let selected {
                    MediaLibrarySourcePreview(store:store,asset:selected).id("\(store.document.id)|\(selected.id)")
                    Divider().padding(.vertical,6)
                }
                if assets.isEmpty {
                    Image(systemName:store.document.assets.isEmpty ? "photo.on.rectangle.angled":"magnifyingglass").font(.title).foregroundStyle(.secondary).padding(24).accessibilityLabel(store.document.assets.isEmpty ? "Import media to begin":"No matching media")
                } else if grid {
                    LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10){ForEach(assets){asset in cell(asset)}}
                } else {LazyVStack(spacing:6){ForEach(assets){asset in cell(asset)}}}
            }.frame(minHeight:100)
            HStack{Text("\(assets.count) items").font(.caption).foregroundStyle(.secondary);Spacer();if store.busy{ProgressView(value:store.importProgress).frame(width:60)}}
        }
        .onChange(of:store.document.id){_,_ in store.librarySelection=nil;folder="all"}
        .onChange(of:store.document.library?.bins){_,bins in if UUID(uuidString:folder) != nil && !(bins ?? []).contains(where:{$0.id.uuidString==folder}){folder="all"}}
    }
    private var folderTitle:String {
        if folder=="all"{return "All Media"};if folder=="favorites"{return "Favorites"};if folder=="unfiled"{return "Unfiled"}
        return store.mediaLibrary.bins.first{$0.id.uuidString==folder}?.name ?? "All Media"
    }
    private func createBin(){
        if let editingBinID {
            store.editLibrary{library in if let index=library.bins.firstIndex(where:{$0.id==editingBinID}){library.bins[index].name=binName.trimmingCharacters(in:.whitespacesAndNewlines)}}
            if store.mediaLibrary.bins.first(where:{$0.id==editingBinID})?.name==binName.trimmingCharacters(in:.whitespacesAndNewlines){creatingBin=false}
        }else if let id=store.createLibraryBin(binName){folder=id.uuidString;creatingBin=false}
    }
    private func cell(_ asset:MediaAsset)->some View {
        let entry=store.mediaLibrary.entry(for:asset.id)
        return Button{store.librarySelection=asset.id}label:{
            Group {
                if grid {
                    VStack(alignment:.leading,spacing:4){MediaLibraryThumbnail(asset:asset).frame(height:58);Text(name(asset)).lineLimit(2);details(asset)}
                } else {
                    HStack(spacing:8){MediaLibraryThumbnail(asset:asset).frame(width:44,height:32);VStack(alignment:.leading,spacing:3){Text(name(asset)).lineLimit(1);details(asset)};Spacer(minLength:0)}
                }
            }.font(.caption).padding(5).frame(maxWidth:.infinity,alignment:.leading)
                .background(store.librarySelection==asset.id ? Color.accentColor.opacity(0.18):Color.white.opacity(0.035),in:RoundedRectangle(cornerRadius:5))
                .overlay(alignment:.topTrailing){if entry.isFavorite{Image(systemName:"star.fill").font(.caption2).padding(4).foregroundStyle(.yellow)}}
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(name(asset)), \(asset.kind.rawValue), \(String(format:"%.2f",asset.duration.seconds)) seconds")
            .accessibilityAddTraits(store.librarySelection==asset.id ? .isSelected:[])
            .onDrag{NSItemProvider(object:(store.libraryDrag(for:asset.id) ?? "") as NSString)}
            .contextMenu {
                Button(entry.isFavorite ? "Unfavorite":"Favorite"){store.updateLibraryEntry(asset.id){$0.isFavorite.toggle()}}
                Menu("Move to Folder"){
                    Button("Unfiled"){store.updateLibraryEntry(asset.id){$0.binID=nil}}
                    ForEach(store.mediaLibrary.bins){bin in Button(bin.name){store.updateLibraryEntry(asset.id){$0.binID=bin.id}}}
                }
                Button("Add Selection to New Track"){store.addLibraryAsset(asset.id)}
                Button("Reveal Original in Finder"){NSWorkspace.shared.activateFileViewerSelecting([asset.url])}
                Button("Remove from Library",role:.destructive){store.removeLibraryAsset(asset.id)}.disabled(!store.canRemoveLibraryAsset(asset.id))
            }
    }
    private func details(_ asset:MediaAsset)->some View {
        HStack(spacing:4){Image(systemName:asset.kind == .audio ? "waveform":asset.kind == .image ? "photo":"film");Text(String(format:"%.2f s",asset.duration.seconds)).monospacedDigit()}.font(.caption2).foregroundStyle(.secondary)
    }
}

private struct MediaLibraryThumbnail:View {
    let asset:MediaAsset
    @State private var image:CGImage?
    var body:some View {
        ZStack{Color.black.opacity(0.45);if let image{Image(decorative:image,scale:1).resizable().scaledToFit()}else{Image(systemName:asset.kind == .audio ? "waveform":"photo").foregroundStyle(.secondary)}}
            .clipShape(RoundedRectangle(cornerRadius:3))
            .task(id:asset.preparedURL ?? asset.url){
                image=nil
                guard asset.kind != .audio else{return}
                let thumbnail=try? await MediaPipeline().thumbnail(asset:asset)
                if !Task.isCancelled{image=thumbnail}
            }
    }
}

private struct MediaLibrarySourcePreview:View {
    @ObservedObject var store:EditorStore
    let asset:MediaAsset
    @StateObject private var preview=MediaLibraryPreviewPlayer()
    @State private var sourceIn=0.0
    @State private var sourceOut=1.0
    @State private var title=""
    @State private var destination="new"
    private var sourceURL:URL{asset.preparedURL ?? asset.url}
    private var entry:MediaLibrary.Entry{store.mediaLibrary.entry(for:asset.id)}
    private var compatibleTracks:[Track]{store.document.sequence.tracks.filter{$0.kind == (asset.kind == .video ? .video:asset.kind == .audio ? .audio:.image) && !$0.isLocked && !TrackDuplication.isMulticamMember($0,in:store.document)}}
    private var validRange:Bool{
        guard sourceIn.isFinite,sourceOut.isFinite,sourceIn>=0,sourceOut<=asset.duration.seconds,
              sourceOut<=86400 else{return false}
        return (try? MediaLibrary.validateRange(start:sourceTime(sourceIn),end:sourceTime(sourceOut),asset:asset)) != nil
    }
    var body:some View {
        VStack(spacing:8){
            HStack{TextField("Media name",text:$title).textFieldStyle(.plain).onSubmit{store.updateLibraryEntry(asset.id){$0.name=title}}
                Button{store.updateLibraryEntry(asset.id){$0.isFavorite.toggle()}}label:{Image(systemName:entry.isFavorite ? "star.fill":"star").frame(width:24,height:24)}.help("Favorite media").accessibilityLabel("Favorite media").accessibilityValue(entry.isFavorite ? "On":"Off")
                Button{preview.close();store.librarySelection=nil}label:{Image(systemName:"xmark").frame(width:22,height:22)}.help("Close source preview").accessibilityLabel("Close source preview")
            }
            if let failure=preview.failure {
                HStack {
                    Label(failure,systemImage:"exclamationmark.triangle").font(.caption)
                    Spacer()
                    Button("Retry Preview",action:openPreview)
                }
            }else if asset.kind == .image {
                MediaLibraryThumbnail(asset:asset).frame(height:100)
            }else{
                LibraryPlayerSurface(player:preview.player).frame(height:100).accessibilityLabel("Source preview")
                Slider(value:Binding(get:{min(asset.duration.seconds,max(0,preview.position))},set:{preview.seek($0)}),in:0...max(0.001,asset.duration.seconds)).accessibilityLabel("Source position seconds")
                HStack{Text(String(format:"%.3f s",preview.position)).monospacedDigit();Spacer()
                    Button("In"){sourceIn=min(preview.position,sourceOut);saveRange()}
                        .disabled(preview.position>=sourceOut || !store.libraryEditingAllowed)
                        .accessibilityLabel("Set source In at preview position")
                    Button("Out"){sourceOut=min(asset.duration.seconds,preview.position);saveRange()}
                        .disabled(preview.position<=sourceIn || !store.libraryEditingAllowed)
                        .accessibilityLabel("Set source Out at preview position")
                }.font(.caption)
            }
            HStack(spacing:5){
                Text("In").font(.caption)
                TextField("In",value:$sourceIn,format:.number.precision(.fractionLength(3))).textFieldStyle(.roundedBorder).accessibilityLabel("Source In seconds").onSubmit(saveRange).disabled(asset.kind == .image)
                Text("Out").font(.caption)
                TextField("Out",value:$sourceOut,format:.number.precision(.fractionLength(3))).textFieldStyle(.roundedBorder).accessibilityLabel("Source Out seconds").onSubmit(saveRange)
                Button{sourceIn=0;sourceOut=asset.duration.seconds;saveRange()}label:{Image(systemName:"arrow.counterclockwise")}.help("Use whole recording").accessibilityLabel("Reset source range")
            }
            HStack{
                Menu{Button("Unfiled"){store.updateLibraryEntry(asset.id){$0.binID=nil}};ForEach(store.mediaLibrary.bins){bin in Button(bin.name){store.updateLibraryEntry(asset.id){$0.binID=bin.id}}}}label:{Label(store.mediaLibrary.bins.first{$0.id==entry.binID}?.name ?? "Unfiled",systemImage:"folder").lineLimit(1)}.accessibilityLabel("Source folder")
                Spacer()
                if let width=entry.width,let height=entry.height,width>0{Text("\(width)×\(height)").font(.caption2).foregroundStyle(.secondary)}
            }
            Picker("Add to",selection:$destination){Text("New Track").tag("new");ForEach(compatibleTracks){track in Text(track.name).tag(track.id.uuidString)}}.accessibilityLabel("Library destination track")
            HStack{
                Text(String(format:"%.3f s",sourceOut-sourceIn)).font(.caption).monospacedDigit().foregroundStyle(validRange ? Color.secondary:Color.red)
                Spacer()
                Button{
                    if store.addLibraryAsset(asset.id,sourceStart:sourceTime(sourceIn),sourceEnd:sourceTime(sourceOut),trackID:UUID(uuidString:destination)){preview.pause()}
                }label:{Label("Add",systemImage:"plus.rectangle.on.rectangle")}
                    .accessibilityLabel("Add source range to timeline")
                    .disabled(!validRange || !store.libraryEditingAllowed)
            }
        }
        .onAppear{store.stopPlayback();loadRange();title=store.mediaLibrary.displayName(for:asset);openPreview()}
        .onChange(of:asset){old,new in
            if old.duration != new.duration{loadRange()}
            if old.url != new.url || old.preparedURL != new.preparedURL || old.kind != new.kind{openPreview()}
            if entry.name==nil{title=store.mediaLibrary.displayName(for:asset)}
        }
        .onChange(of:entry){old,new in
            if old.sourceIn != new.sourceIn || old.sourceOut != new.sourceOut {
                loadRange()
            }
            if old.name != new.name {title=store.mediaLibrary.displayName(for:asset)}
        }
        .onChange(of:compatibleTracks.map(\.id)){_,ids in
            if let id=UUID(uuidString:destination),!ids.contains(id){destination="new"}
        }
        .onChange(of:store.playing){_,playing in if playing{preview.pause()}}
        .onDisappear{preview.close()}
    }
    private func loadRange(){
        let range=store.mediaLibrary.range(for:asset)
        sourceIn=range.start.seconds;sourceOut=range.end.seconds
    }
    private func openPreview(){preview.open(sourceURL,playable:asset.kind != .image)}
    private func sourceTime(_ seconds:Double)->RationalTime{
        let range=store.mediaLibrary.range(for:asset)
        if seconds==range.start.seconds{return range.start}
        if seconds==range.end.seconds{return range.end}
        if seconds>=asset.duration.seconds{return asset.duration}
        return .init(value:Int64((min(86400,max(0,seconds))*48000).rounded()),timescale:48000)
    }
    private func saveRange(){guard validRange else{return};store.setLibraryRange(asset.id,start:sourceTime(sourceIn),end:sourceTime(sourceOut))}
}

@MainActor private final class MediaLibraryPreviewPlayer:ObservableObject {
    let player=AVPlayer()
    @Published var position=0.0
    @Published var failure:String?
    private var observer:Any?
    private var statusObserver:NSKeyValueObservation?
    private var session=UUID()
    func open(_ url:URL,playable:Bool){
        close()
        guard FileManager.default.fileExists(atPath:url.path) else{failure="Source file unavailable";return}
        guard playable else{return}
        let item=AVPlayerItem(url:url),session=self.session
        player.replaceCurrentItem(with:item)
        statusObserver=item.observe(\.status,options:[.initial,.new]){[weak self] item,_ in
            guard item.status == .failed else{return}
            Task{@MainActor in
                guard self?.session==session else{return}
                self?.failure="Source preview unavailable"
            }
        }
        observer=player.addPeriodicTimeObserver(forInterval:CMTime(value:1,timescale:10),queue:.main){[weak self] time in
            Task{@MainActor in
                if self?.session==session,time.seconds.isFinite{self?.position=max(0,time.seconds)}
            }
        }
    }
    func seek(_ seconds:Double){position=seconds;player.seek(to:CMTime(seconds:seconds,preferredTimescale:48000),toleranceBefore:.zero,toleranceAfter:.zero)}
    func pause(){player.pause()}
    func close(){
        session=UUID()
        player.pause()
        statusObserver?.invalidate();statusObserver=nil
        if let observer{player.removeTimeObserver(observer)}
        observer=nil;player.replaceCurrentItem(with:nil);position=0;failure=nil
    }
}


private struct LibraryPlayerSurface:NSViewRepresentable {
    let player:AVPlayer
    func makeNSView(context:Context)->AVPlayerView {
        let view=AVPlayerView();view.controlsStyle = .floating;view.videoGravity = .resizeAspect;view.player=player;return view
    }
    func updateNSView(_ view:AVPlayerView,context:Context){view.player=player}
}
