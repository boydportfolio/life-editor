import SwiftUI
import LifeCore

struct MissingTitleFont:Identifiable,Equatable {
    var name:String
    var editableCount:Int
    var lockedCount:Int
    var id:String{name}
}

extension EditorStore {
    func missingTitleFonts(catalog:InstalledTitleFonts = .shared)->[MissingTitleFont] {
        var counts:[String:MissingTitleFont]=[:]
        for track in document.sequence.tracks {
            for clip in track.clips {
                guard let name=clip.title?.style?.fontName else{continue}
                var value=counts[name] ?? .init(name:name,editableCount:0,lockedCount:0)
                if track.isLocked{value.lockedCount+=1}else{value.editableCount+=1}
                counts[name]=value
            }
        }
        return counts.values.filter{catalog.face(named:$0.name)==nil}.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}
    }

    /// Replace one exact missing PostScript name in editable clips. Locked
    /// tracks retain their original references and remain in the missing list.
    @discardableResult func replaceMissingTitleFont(_ name:String,with replacement:String,catalog:InstalledTitleFonts = .shared)->Bool {
        guard catalog.face(named:name)==nil,catalog.face(named:replacement) != nil else{return false}
        var next=document
        for track in next.sequence.tracks.indices where !next.sequence.tracks[track].isLocked {
            for clip in next.sequence.tracks[track].clips.indices {
                if next.sequence.tracks[track].clips[clip].title?.style?.fontName==name {
                    next.sequence.tracks[track].clips[clip].title?.style?.fontName=replacement
                }
            }
        }
        guard next != document else{return false}
        replace(next)
        guard document==next else{return false}
        if let family=catalog.face(named:replacement)?.family{FontPreferences.remember(family)}
        return true
    }
}

/// A project-wide repair is explicit and separate from changing the selected font.
struct MissingFontControls:View {
    @ObservedObject var store:EditorStore
    let catalog:InstalledTitleFonts
    @State private var expanded=false
    @State private var source=""
    @State private var family="Helvetica"
    @State private var replacement="Helvetica-Bold"
    @State private var search=""
    private var missing:[MissingTitleFont]{store.missingTitleFonts(catalog:catalog)}
    private var selected:MissingTitleFont?{missing.first{$0.name==source} ?? missing.first}
    private var families:[String]{catalog.families.filter{search.isEmpty || $0.localizedStandardContains(search) || $0==family}}
    var body:some View {
        if !missing.isEmpty {
            Button{expanded=true}label:{Label("Missing fonts (\(missing.count))",systemImage:"exclamationmark.triangle").font(.caption)}
                .buttonStyle(.plain).foregroundStyle(.orange).help("Review and replace unavailable project fonts")
                .accessibilityLabel("Review \(missing.count) missing project fonts")
                .popover(isPresented:$expanded){
                    VStack(alignment:.leading,spacing:12){
                        HStack{Text("Missing Fonts").font(.headline);Spacer();Button{expanded=false}label:{Image(systemName:"xmark")}.buttonStyle(.plain).accessibilityLabel("Close missing fonts")}
                        if let selected {
                            Picker("Missing font",selection:Binding(get:{selected.name},set:{source=$0})){
                                ForEach(missing){item in Text(item.name).tag(item.name)}
                            }
                            TextField("Search installed fonts",text:$search).textFieldStyle(.roundedBorder).accessibilityLabel("Search replacement font families")
                            Picker("Replace with",selection:$family){ForEach(families,id:\.self){Text($0).tag($0)}}
                                .onChange(of:family){_,value in replacement=catalog.matchingFace(in:value,from:replacement)?.name ?? ""}
                            Picker("Face",selection:$replacement){ForEach(catalog.faces(in:family)){Text($0.label).tag($0.name)}}
                                .accessibilityLabel("Replacement font face")
                            Text("Aa 123").font(.custom(replacement,size:24)).frame(maxWidth:.infinity,minHeight:40).accessibilityLabel("Replacement font preview")
                            if selected.lockedCount>0 {
                                Label("\(selected.lockedCount) on locked tracks will remain unchanged",systemImage:"lock").font(.caption).foregroundStyle(.secondary)
                            }
                            Button("Replace in \(selected.editableCount) titles and captions"){
                                store.replaceMissingTitleFont(selected.name,with:replacement,catalog:catalog)
                            }.disabled(selected.editableCount==0 || catalog.face(named:replacement)==nil)
                                .help("Replace this exact font in all unlocked tracks; undo restores every original reference")
                        }else{Text("All project fonts are available.").font(.caption)}
                    }.padding(16).frame(width:380)
                    .onAppear{
                        if !catalog.families.contains(family),let first=catalog.families.first{family=first}
                        if !catalog.faces(in:family).contains(where:{$0.name==replacement}){replacement=catalog.matchingFace(in:family,from:replacement)?.name ?? ""}
                    }
                }
        }
    }
}
