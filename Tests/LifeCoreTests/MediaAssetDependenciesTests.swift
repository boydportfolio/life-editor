import Foundation
import Testing
import LifeCore

@Test func mediaDependencyClosureRetainsOriginalAndRejectsMissingIdentities()throws {
    let source=MediaAsset(url:URL(fileURLWithPath:"/tmp/source.wav"),kind:.audio,duration:.init(value:1,timescale:1))
    let derived=MediaAsset(url:source.url,kind:.audio,duration:source.duration,preparedURL:URL(fileURLWithPath:"/tmp/prepared.wav"),derivation:.init(sourceAssetID:source.id,sourceStart:.zero,sourceDuration:source.duration,operation:.reverse))
    let unrelated=MediaAsset(url:URL(fileURLWithPath:"/tmp/other.wav"),kind:.audio,duration:source.duration)
    #expect(try MediaAssetDependencies.required(for:[derived.id],in:[derived,unrelated,source])==[derived,source])
    #expect(throws:DocumentError.invalidTiming){try MediaAssetDependencies.required(for:[derived.id],in:[derived])}
    #expect(throws:DocumentError.duplicateID){try MediaAssetDependencies.required(for:[source.id],in:[source,source])}
}
