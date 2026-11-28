import Foundation

/// Source-only jobs must not inherit the project's output attenuation, track
/// routing or visual curves. Required prepared-media provenance remains intact.
public enum AudioSourceIsolation {
    public static func document(assetID:UUID,start:RationalTime,duration:RationalTime,in project:ProjectDocument)throws->ProjectDocument {
        let assets=try MediaAssetDependencies.required(for:[assetID],in:project.assets)
        let source=Clip(assetID:assetID,duration:duration,sourceStart:start)
        let isolated=ProjectDocument(sequence:.init(settings:.init(width:64,height:64),tracks:[.init(name:"Source audio",kind:.audio,clips:[source])]),assets:assets)
        try isolated.validate()
        return isolated
    }
}
