import SwiftUI
import AppKit
import UniformTypeIdentifiers
import LifeCore
import LifeMedia

struct LUTControls:View {
    @ObservedObject var store:EditorStore
    @State private var importer=false
    @State private var replacing:UUID?
    @State private var importing=false
    @State private var job:Task<Void,Never>?
    @State private var previews:[UUID:CGImage]=[:]
    private var effects:[EffectInstance]{(store.selectedClip?.effects ?? []).filter{$0.stableID==CubeLUT.stableID}}
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            Button{replacing=nil;importer=true}label:{Label("Import a color look",systemImage:"square.and.arrow.down").fontWeight(.semibold).frame(maxWidth:.infinity).padding(14).background(Color.accentColor.opacity(0.2),in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain).disabled(!store.canEditSelectedLUT || importing)
            if importing{HStack{ProgressView().controlSize(.small);Text("Reading look…");Spacer();Button("Cancel"){job?.cancel()}.buttonStyle(.plain)}}
            if effects.isEmpty {
                VStack(spacing:12){Image(systemName:"cube.transparent").font(.system(size:34));Text("Bring your own look").font(.headline);Text("Import an SDR 3D .cube file. The look is saved with your project.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)}.frame(maxWidth:.infinity).padding(.vertical,18)
            }
            ForEach(effects){effect in
                if let lut=effect.cubeLUT{
                    VStack(alignment:.leading,spacing:12){
                        if let image=previews[effect.id]{Image(decorative:image,scale:1).resizable().aspectRatio(contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:10))}
                        HStack{VStack(alignment:.leading,spacing:3){Text(lut.name).font(.headline).lineLimit(2);Text("\(lut.dimension) × \(lut.dimension) × \(lut.dimension)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)};Spacer()}
                        EditorToggleCard(title:"Apply look",symbol:"cube",isOn:Binding(get:{store.selectedClip?.effects?.first{$0.id==effect.id}?.isEnabled ?? true},set:{_ in store.toggleLUT(effect.id)}))
                        EditorNumericControl(title:"Strength",value:Binding(get:{store.selectedClip?.effects?.first{$0.id==effect.id}?.strength ?? 1},set:{store.setLUTStrength($0,effectID:effect.id)}),range:0...1,step:0.01,format:"%.3f",onEditingChanged:{if $0{store.beginGesture()}else{store.endGesture()}})
                        HStack{
                            action("Replace",symbol:"arrow.triangle.2.circlepath"){replacing=effect.id;importer=true}
                            action("Remove",symbol:"trash"){store.removeLUT(effect.id)}
                        }
                    }.padding(12).background(.white.opacity(0.04),in:RoundedRectangle(cornerRadius:14)).disabled(!store.canEditSelectedLUT || importing)
                }
            }
            Text("SDR .cube · 2–65 points · up to 16 MB").font(.caption2).foregroundStyle(.secondary)
        }
        .fileImporter(isPresented:$importer,allowedContentTypes:[UTType(filenameExtension:"cube") ?? .plainText],allowsMultipleSelection:false){result in
            switch result{case .success(let urls):if let url=urls.first{load(url)};case .failure(let failure):if (failure as? CocoaError)?.code != .userCancelled{store.error=failure.localizedDescription}}
        }
        .task(id:effects){
            var images:[UUID:CGImage]=[:]
            for effect in effects {
                do{images[effect.id]=try await EffectThumbnails.shared.image(effects:[effect]);try Task.checkCancellation()}
                catch{if Task.isCancelled{return}}
            }
            previews=images
        }
        .onChange(of:store.selection){_,_ in job?.cancel()}
        .onDisappear{job?.cancel()}
    }
    private func action(_ title:String,symbol:String,action:@escaping()->Void)->some View {
        Button(action:action){Label(title,systemImage:symbol).font(.caption.weight(.medium)).frame(maxWidth:.infinity).padding(10).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
    }
    private func load(_ url:URL){
        guard let clipID=store.selection,store.canEditSelectedLUT else{return}
        let baseline=store.document,effectID=replacing
        importing=true
        job=Task{@MainActor in
            defer{importing=false;job=nil}
            let read=Task.detached(priority:.userInitiated){
                let scoped=url.startAccessingSecurityScopedResource();defer{if scoped{url.stopAccessingSecurityScopedResource()}}
                let attributes=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
                guard attributes.isRegularFile == true else{throw CocoaError(.fileReadUnsupportedScheme)}
                guard (attributes.fileSize ?? 0)<=CubeLUT.maximumTextBytes else{throw CubeLUTError.tooLarge}
                let file=try FileHandle(forReadingFrom:url);defer{try? file.close()}
                let data=try file.read(upToCount:CubeLUT.maximumTextBytes+1) ?? Data()
                try Task.checkCancellation()
                return try CubeLUT.parse(data,fallbackName:url.deletingPathExtension().lastPathComponent)
            }
            do{
                let lut=try await withTaskCancellationHandler{try await read.value}onCancel:{read.cancel()}
                try Task.checkCancellation()
                store.applyLUT(lut,to:clipID,replacing:effectID,baseline:baseline)
            }catch is CancellationError{}catch{store.error=error.localizedDescription}
        }
    }
}
