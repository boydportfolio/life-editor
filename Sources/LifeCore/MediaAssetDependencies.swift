import Foundation

/// Isolated jobs and clip clipboards must retain the original behind a prepared
/// edit, even when only the prepared recording is directly used by a clip.
public enum MediaAssetDependencies {
    public static func required(for ids:Set<UUID>,in assets:[MediaAsset])throws->[MediaAsset] {
        guard Set(assets.map(\.id)).count==assets.count else{throw DocumentError.duplicateID}
        let lookup=Dictionary(uniqueKeysWithValues:assets.map{($0.id,$0)})
        var required=Set<UUID>(),pending=Array(ids)
        while let id=pending.popLast() {
            guard let asset=lookup[id] else{throw DocumentError.invalidTiming}
            guard required.insert(id).inserted else{continue}
            if let source=asset.derivation?.sourceAssetID{pending.append(source)}
        }
        return assets.filter{required.contains($0.id)}
    }
}
