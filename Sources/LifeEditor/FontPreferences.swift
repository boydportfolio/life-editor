import Foundation

/// Local browsing preferences never replace a missing saved font or package fonts.
enum FontPreferences {
    static let favoritesKey="favoriteFontFamilies",recentsKey="recentFontFamilies"
    static func names(_ data:String)->[String] {
        guard data.utf8.count<=65536,let bytes=data.data(using:.utf8),let names=try? JSONDecoder().decode([String].self,from:bytes),names.count<=128 else{return []}
        var seen=Set<String>()
        return names.filter{!$0.isEmpty && $0.utf8.count<=1024 && seen.insert($0).inserted}
    }
    static func encoded(_ names:[String])->String {
        let bounded=Array(names.prefix(128))
        return (try? JSONEncoder().encode(bounded)).flatMap{String(data:$0,encoding:.utf8)} ?? "[]"
    }
    static func remember(_ family:String,in defaults:UserDefaults = .standard) {
        guard !family.isEmpty,family.utf8.count<=1024 else{return}
        var recent=names(defaults.string(forKey:recentsKey) ?? "[]");recent.removeAll{$0==family};recent.insert(family,at:0)
        defaults.set(encoded(Array(recent.prefix(20))),forKey:recentsKey)
    }
}
