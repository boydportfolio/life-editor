import Foundation
import CryptoKit
import LifeCore

extension EditorStore {
    var mediaLibrary:MediaLibrary { document.library ?? .init() }
    var libraryEditingAllowed:Bool { !terminating && placementProposal == nil && !(playing && switchArmed) }

    func editLibrary(_ update:(inout MediaLibrary)throws->Void) {
        guard libraryEditingAllowed else { error="Apply or cancel the placement preview, and stop camera recording first.";return }
        var next=document, library=mediaLibrary
        do {
            try update(&library)
            next.library=library
            try next.validate()
            if next != document { replace(next) }
        } catch { self.error=Self.message(error) }
    }
    func updateLibraryEntry(_ id:UUID,_ update:(inout MediaLibrary.Entry)->Void) {
        guard document.assets.contains(where:{$0.id==id}) else{return}
        editLibrary { library in
            var entry=library.entry(for:id); update(&entry)
            if let index=library.entries.firstIndex(where:{$0.assetID==id}) { library.entries[index]=entry }
            else { library.entries.append(entry) }
        }
    }
    @discardableResult func createLibraryBin(_ name:String)->UUID? {
        let trimmed=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !trimmed.isEmpty else{return nil}
        let bin=MediaLibrary.Bin(name:trimmed)
        editLibrary{$0.bins.append(bin)}
        return document.library?.bins.contains(where:{$0.id==bin.id}) == true ? bin.id:nil
    }
    func removeLibraryBin(_ id:UUID) {
        editLibrary { library in
            library.bins.removeAll{$0.id==id}
            for index in library.entries.indices where library.entries[index].binID==id {library.entries[index].binID=nil}
        }
    }
    func canRemoveLibraryAsset(_ id:UUID)->Bool {
        !document.sequence.tracks.contains(where:{$0.clips.contains(where:{$0.assetID==id})}) &&
        !document.assets.contains(where:{$0.derivation?.sourceAssetID==id}) &&
        !document.sequence.multicamGroups.contains(where:{$0.angleAssetIDs.contains(id) || $0.masterAudioAssetID==id || ($0.audioAssetIDs ?? []).contains(id)})
    }
    func removeLibraryAsset(_ id:UUID) {
        guard libraryEditingAllowed,canRemoveLibraryAsset(id) else{error="Remove this recording's timeline clips, prepared edits and multicam membership first.";return}
        var next=document
        next.assets.removeAll{$0.id==id};next.library?.entries.removeAll{$0.assetID==id}
        replace(next)
        if document==next,librarySelection==id{librarySelection=nil}
    }
    func setLibraryRange(_ id:UUID,start:RationalTime,end:RationalTime) {
        updateLibraryEntry(id){$0.sourceIn=start;$0.sourceOut=end}
    }
    func libraryDrag(for id:UUID)->String? {
        guard let asset=document.assets.first(where:{$0.id==id}),
              let revision=librarySourceRevision(asset) else{return nil}
        let range=mediaLibrary.range(for:asset)
        return MediaLibraryDrag(projectID:document.id,assetID:id,sourceIn:range.start,sourceOut:range.end,sourceRevision:revision).string
    }
    private func librarySourceRevision(_ asset:MediaAsset)->String? {
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        guard let data=try? encoder.encode(asset) else{return nil}
        return Data(SHA256.hash(data:data)).base64EncodedString()
    }
    private func currentLibraryDrag(_ payload:String)throws->MediaLibraryDrag {
        let drag=try MediaLibraryDrag.decode(payload)
        guard drag.projectID==document.id else{throw MediaLibraryError.foreignProject}
        guard let asset=document.assets.first(where:{$0.id==drag.assetID}) else{throw MediaLibraryError.invalidEntry}
        let range=mediaLibrary.range(for:asset)
        guard let revision=drag.sourceRevision,revision==librarySourceRevision(asset),
              drag.sourceIn==range.start,drag.sourceOut==range.end else{throw MediaLibraryError.staleSource}
        return drag
    }
    @discardableResult func dropLibraryMedia(_ payload:String,at:RationalTime,trackID:UUID? = nil)->Bool {
        do {
            let drag=try currentLibraryDrag(payload)
            return addLibraryAsset(drag.assetID,at:at,trackID:trackID)
        }catch{self.error=Self.message(error);return false}
    }
    func libraryPlacement(_ payload:String,at:RationalTime,trackID:UUID? = nil)throws->(document:ProjectDocument,clipID:UUID) {
        let drag=try currentLibraryDrag(payload)
        return try libraryPlacement(assetID:drag.assetID,sourceStart:nil,sourceEnd:nil,at:at,trackID:trackID)
    }
    private func libraryPlacement(assetID id:UUID,sourceStart:RationalTime?,sourceEnd:RationalTime?,at:RationalTime,
                                  trackID:UUID?)throws->(document:ProjectDocument,clipID:UUID) {
        guard libraryEditingAllowed else{throw MediaLibraryError.invalidEntry}
        guard let asset=document.assets.first(where:{$0.id==id}) else{throw MediaLibraryError.invalidEntry}
        let range=mediaLibrary.range(for:asset),entry=mediaLibrary.entry(for:id)
        var baseline=document
        let start=sourceStart ?? range.start,end=sourceEnd ?? range.end
        if start != range.start || end != range.end {
            var library=mediaLibrary
            var updated=entry
            updated.sourceIn=start
            updated.sourceOut=end
            if let index=library.entries.firstIndex(where:{$0.assetID==id}){library.entries[index]=updated}
            else{library.entries.append(updated)}
            baseline.library=library
        }
        if asset.kind == .video,
           !baseline.sequence.tracks.contains(where:{$0.kind == .video && !$0.clips.isEmpty}),
           let width=entry.width,let height=entry.height,let rate=entry.frameRate {
            baseline.sequence.settings=Self.firstVideoSettings(width:width,height:height,rate:rate,current:baseline.sequence.settings)
        }
        return try MediaLibraryEditing.placing(assetID:id,sourceIn:start,sourceOut:end,
                                               at:at,trackID:trackID,in:baseline)
    }
    @discardableResult func addLibraryAsset(_ id:UUID,sourceStart:RationalTime? = nil,sourceEnd:RationalTime? = nil,
                                          at:RationalTime? = nil,trackID:UUID? = nil)->Bool {
        guard libraryEditingAllowed else{error="Apply or cancel the placement preview, and stop camera recording first.";return false}
        do {
            let candidate=try libraryPlacement(assetID:id,sourceStart:sourceStart,sourceEnd:sourceEnd,at:at ?? playheadTime,trackID:trackID)
            replace(candidate.document)
            guard document==candidate.document else{return false}
            selection=candidate.clipID;selectedTransition=nil
            return true
        }catch{self.error=Self.message(error);return false}
    }
}
