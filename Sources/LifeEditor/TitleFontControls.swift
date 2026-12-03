import SwiftUI
import LifeCore

struct TitleFontControls:View {
    @ObservedObject var store:EditorStore
    @State private var choosingFamily=false
    @State private var search=""
    @State private var scope="all"
    @AppStorage(FontPreferences.favoritesKey) private var favoriteFonts="[]"
    @AppStorage(FontPreferences.recentsKey) private var recentFonts="[]"
    let catalog:InstalledTitleFonts
    init(store:EditorStore,catalog:InstalledTitleFonts = .shared){self.store=store;self.catalog=catalog}
    var currentName:String{store.selectedClip?.title?.style?.fontName ?? "Helvetica-Bold"}
    private var current:InstalledTitleFonts.Face?{catalog.face(named:currentName)}
    private var families:[String]{
        let available=catalog.families
        let ordered=scope=="recent" ? FontPreferences.names(recentFonts).filter{available.contains($0)}:available
        return ordered.filter{(search.isEmpty || $0.localizedStandardContains(search)) && (scope != "favorites" || FontPreferences.names(favoriteFonts).contains($0))}
    }
    private var sample:String {String((store.selectedClip?.title?.text ?? "Life Editor").replacingOccurrences(of:"\n",with:" ").prefix(32))}
    var body:some View {
        VStack(spacing:8){
            HStack{
                Text("Font")
                Button{search="";choosingFamily=true}label:{
                    HStack{Text(current?.family ?? currentName).lineLimit(1).truncationMode(.middle);Spacer(minLength:4);Image(systemName:"chevron.up.chevron.down").font(.caption2)}
                }.accessibilityLabel("Font family: "+(current?.family ?? currentName)).help("Choose installed font family")
                    .popover(isPresented:$choosingFamily){
                        VStack(spacing:8){
                            TextField("Search fonts",text:$search).textFieldStyle(.roundedBorder).accessibilityLabel("Search installed font families")
                            Picker("Show fonts",selection:$scope){Text("All").tag("all");Text("Favorites").tag("favorites");Text("Recent").tag("recent")}.pickerStyle(.segmented)
                            ScrollView{
                                LazyVStack(spacing:2){
                                    ForEach(families,id:\.self){family in
                                        HStack(spacing:4){
                                        Button{selectFamily(family);choosingFamily=false}label:{
                                            HStack{VStack(alignment:.leading,spacing:3){Text(family).font(.caption).foregroundStyle(.secondary).lineLimit(1);Text(sample).font(.custom(catalog.matchingFace(in:family,from:currentName)?.name ?? family,size:16)).lineLimit(1)};Spacer();if current?.family==family{Image(systemName:"checkmark")}}.padding(.horizontal,8).frame(minHeight:48).contentShape(Rectangle())
                                        }.buttonStyle(.plain).accessibilityAddTraits(current?.family==family ? .isSelected:[]).help(family)
                                        Button{toggleFavorite(family)}label:{Image(systemName:FontPreferences.names(favoriteFonts).contains(family) ? "star.fill":"star").frame(width:28,height:28)}.buttonStyle(.plain).accessibilityLabel("Favorite "+family).accessibilityValue(FontPreferences.names(favoriteFonts).contains(family) ? "On":"Off")
                                        }
                                    }
                                    if families.isEmpty{Text("No matching fonts").font(.caption).foregroundStyle(.secondary).padding()}
                                }
                            }
                        }.padding(12).frame(width:320,height:400)
                    }
            }
            if let current {
                Picker("Face",selection:Binding(get:{currentName},set:{selectFace($0)})){
                    if !catalog.faces(in:current.family).contains(where:{$0.name==currentName}){Text(current.label).tag(currentName)}
                    ForEach(catalog.faces(in:current.family)){face in Text(face.label).tag(face.name)}
                }.accessibilityLabel("Font face and weight").help("Choose font face and weight")
            }else{
                Label("Missing font",systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    .help(currentName).accessibilityLabel("Missing font: "+currentName)
            }
            MissingFontControls(store:store,catalog:catalog)
        }
    }
    func selectFamily(_ family:String){
        guard let face=catalog.matchingFace(in:family,from:currentName) else{return}
        selectFace(face.name)
    }
    func selectFace(_ name:String){
        guard catalog.face(named:name) != nil,name != currentName else{return}
        store.editSelected{clip in
            guard var title=clip.title else{return};var style=title.style ?? .init();style.fontName=name;title.style=style;clip.title=title
        }
        if store.selectedClip?.title?.style?.fontName==name,let family=catalog.face(named:name)?.family{FontPreferences.remember(family)}
    }
    private func toggleFavorite(_ family:String){
        var favorites=FontPreferences.names(favoriteFonts)
        if favorites.contains(family){favorites.removeAll{$0==family}}else if favorites.count<128{favorites.append(family)}
        favoriteFonts=FontPreferences.encoded(favorites)
    }
}
