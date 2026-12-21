import Foundation
import Testing
@testable import LifeMedia

@Test func masterCacheAtomicDeletionRechecksLeasesAfterAnEarlierSnapshot()throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("life-master-cache-"+UUID().uuidString)
    let folder=root.appendingPathComponent("org.lifeeditor.audio")
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
    let url=folder.appendingPathComponent(String(repeating:"a",count:64)+".wav")
    try Data([1,2,3]).write(to:url)
    let earlier=CacheLease.activeURLs,canonical=url.standardizedFileURL.resolvingSymlinksInPath()
    #expect(!earlier.contains(canonical))
    let storage=CacheStorage(root:root)
    do {
        let lease=CacheLease([url])
        try withExtendedLifetime(lease){
            let removed = try CacheLease.removeIfUnleased(url)
            #expect(!removed)
            let retainedBytes = try storage.cleanup(budget:0)
            #expect(retainedBytes == 3)
            #expect(FileManager.default.fileExists(atPath:url.path))
        }
    }
    #expect(try storage.cleanup(budget:0)==0)
    #expect(!FileManager.default.fileExists(atPath:url.path))
}
