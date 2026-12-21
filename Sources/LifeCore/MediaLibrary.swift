import Foundation

/// Project-owned organization. Omitted by legacy projects and independent of the edit.
public struct MediaLibrary: Codable, Equatable, Sendable {
    public struct Bin: Identifiable, Codable, Equatable, Sendable {
        public var id: UUID
        public var name: String
        public init(id: UUID = UUID(), name: String) { self.id=id; self.name=name }
    }
    public struct Entry: Identifiable, Codable, Equatable, Sendable {
        public var assetID: UUID
        public var name: String?
        public var binID: UUID?
        public var isFavorite: Bool
        public var sourceIn: RationalTime?
        public var sourceOut: RationalTime?
        public var width: Int?
        public var height: Int?
        public var frameRate: Double?
        public var id: UUID { assetID }
        public init(assetID: UUID, name: String? = nil, binID: UUID? = nil, isFavorite: Bool = false,
                    sourceIn: RationalTime? = nil, sourceOut: RationalTime? = nil,
                    width: Int? = nil, height: Int? = nil, frameRate: Double? = nil) {
            self.assetID=assetID; self.name=name; self.binID=binID; self.isFavorite=isFavorite
            self.sourceIn=sourceIn; self.sourceOut=sourceOut; self.width=width; self.height=height; self.frameRate=frameRate
        }
    }
    public var bins: [Bin]
    public var entries: [Entry]
    public init(bins: [Bin] = [], entries: [Entry] = []) { self.bins=bins; self.entries=entries }
    public func entry(for assetID: UUID) -> Entry { entries.first { $0.assetID == assetID } ?? Entry(assetID:assetID) }
    public func displayName(for asset: MediaAsset) -> String {
        let name=entry(for:asset.id).name?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
        return name.isEmpty ? asset.url.deletingPathExtension().lastPathComponent : name
    }
    public func range(for asset: MediaAsset) -> (start: RationalTime, end: RationalTime) {
        let value=entry(for:asset.id)
        return (value.sourceIn ?? .zero, value.sourceOut ?? asset.duration)
    }
    public func validate(assets:[MediaAsset]) throws {
        guard bins.count<=10_000, entries.count<=100_000,
              Set(bins.map(\.id)).count == bins.count,
              Set(entries.map(\.assetID)).count == entries.count else { throw DocumentError.duplicateID }
        let binIDs=Set(bins.map(\.id))
        guard bins.allSatisfy({ !$0.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && $0.name.utf8.count<=1024 }) else { throw MediaLibraryError.invalidName }
        let assetsByID=Dictionary(assets.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
        for entry in entries {
            guard let asset=assetsByID[entry.assetID], entry.binID.map(binIDs.contains) ?? true,
                  (entry.name?.utf8.count ?? 0)<=1024,
                  entry.width.map({(0...131072).contains($0)}) ?? true,
                  entry.height.map({(0...131072).contains($0)}) ?? true,
                  entry.frameRate.map({$0.isFinite && (0...10000).contains($0)}) ?? true else { throw MediaLibraryError.invalidEntry }
            let range=range(for:asset)
            try Self.validateRange(start:range.start,end:range.end,asset:asset)
        }
    }
    public static func validateRange(start:RationalTime,end:RationalTime,asset:MediaAsset)throws {
        guard start >= .zero, end>start, end<=asset.duration,
              start.timescale<=1_000_000_000,end.timescale<=1_000_000_000,
              end.seconds.isFinite,end.seconds<=86400, asset.kind != .image || start == .zero else { throw MediaLibraryError.invalidRange }
    }
}

public enum MediaLibraryError: LocalizedError {
    case invalidName, invalidEntry, invalidRange, incompatibleTrack, multicamMember, foreignProject, staleSource
    public var errorDescription:String? {
        switch self {
        case .invalidName: return "Use a name between 1 and 1024 bytes."
        case .invalidEntry: return "This library item or folder is unavailable."
        case .invalidRange: return "Choose an In and Out inside the recording, at least one frame or sample apart."
        case .incompatibleTrack: return "Drop this media on a matching video, audio or image track."
        case .multicamMember: return "This recording belongs to a multicam group. Use its camera controls instead."
        case .foreignProject: return "Drag media from this project's library."
        case .staleSource: return "This source changed. Drag it again from the media library."
        }
    }
}

/// A bounded local drag payload; source selections never carry external URLs or file access.
public struct MediaLibraryDrag: Codable, Equatable, Sendable {
    public static let prefix="life.media:"
    public var projectID:UUID
    public var assetID:UUID
    public var sourceIn:RationalTime
    public var sourceOut:RationalTime
    public var sourceRevision:String?
    public init(projectID:UUID,assetID:UUID,sourceIn:RationalTime,sourceOut:RationalTime,sourceRevision:String? = nil) {
        self.projectID=projectID;self.assetID=assetID;self.sourceIn=sourceIn;self.sourceOut=sourceOut
        self.sourceRevision=sourceRevision
    }
    public var string:String? { (try? JSONEncoder().encode(self)).flatMap { String(data:$0,encoding:.utf8) }.map { Self.prefix+$0 } }
    public static func decode(_ string:String)throws->Self {
        guard string.utf8.count<=4096,string.hasPrefix(prefix),let data=String(string.dropFirst(prefix.count)).data(using:.utf8) else { throw MediaLibraryError.invalidEntry }
        return try JSONDecoder().decode(Self.self,from:data)
    }
}

public enum MediaLibraryEditing {
    public static func placing(assetID:UUID,sourceIn:RationalTime,sourceOut:RationalTime,at:RationalTime,
                               trackID:UUID? = nil,in document:ProjectDocument)throws->(document:ProjectDocument,clipID:UUID) {
        try document.validate()
        guard let asset=document.assets.first(where:{$0.id==assetID}) else { throw MediaLibraryError.invalidEntry }
        try MediaLibrary.validateRange(start:sourceIn,end:sourceOut,asset:asset)
        guard !document.sequence.multicamGroups.contains(where:{$0.angleAssetIDs.contains(assetID) || $0.masterAudioAssetID==assetID || ($0.audioAssetIDs ?? []).contains(assetID)}) else { throw MediaLibraryError.multicamMember }
        guard at >= .zero,at.seconds.isFinite,at.seconds<=86400 else { throw DocumentError.invalidTiming }
        let kind:TrackKind=asset.kind == .video ? .video : asset.kind == .audio ? .audio : .image
        var duration=try sourceOut.checkedSubtracting(sourceIn)
        let start:RationalTime
        if asset.kind == .audio {
            // Audio remains sample accurate even in a fractional-frame project.
            start=try FrameRate(numerator:48000).checkedQuantized(at)
            let quantized=try FrameRate(numerator:48000).checkedQuantized(duration)
            duration=quantized>duration ? try quantized.checkedSubtracting(.init(value:1,timescale:48000)):quantized
        } else {
            start=try document.sequence.settings.frameRate.checkedQuantized(at)
            let quantized=try document.sequence.settings.frameRate.checkedQuantized(duration)
            duration=quantized>duration ? try quantized.checkedSubtracting(document.sequence.settings.frameRate.frameDuration):quantized
        }
        guard duration > .zero else { throw MediaLibraryError.invalidRange }
        let library=document.library ?? .init()
        let clip=Clip(name:library.displayName(for:asset),assetID:asset.id,start:start,duration:duration,sourceStart:sourceIn)
        var next=document
        if let trackID {
            guard let index=next.sequence.tracks.firstIndex(where:{$0.id==trackID}) else { throw DocumentError.trackNotFound }
            guard next.sequence.tracks[index].kind==kind else { throw MediaLibraryError.incompatibleTrack }
            guard !next.sequence.tracks[index].isLocked else { throw DocumentError.lockedTrack }
            guard !TrackDuplication.isMulticamMember(next.sequence.tracks[index],in:next) else { throw MediaLibraryError.multicamMember }
            next.sequence.tracks[index].clips.append(clip)
            next.sequence.tracks[index].clips.sort { $0.start<$1.start }
        } else { next.sequence.tracks.append(Track(name:clip.name,kind:kind,clips:[clip])) }
        try next.validate()
        return (next,clip.id)
    }
}
