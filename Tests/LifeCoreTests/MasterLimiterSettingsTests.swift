import Foundation
import Testing
import LifeCore

@Test func masterLimiterSettingsHaveExplicitBypassAndValidatedFiniteControls() throws {
    let defaults=MasterLimiterSettings()
    #expect(!defaults.isEnabled && defaults.ceilingDBTP == -1 && defaults.releaseMS == 50 && defaults.isValid)
    #expect(try JSONDecoder().decode(MasterLimiterSettings.self,from:JSONEncoder().encode(defaults))==defaults)
    for ceiling in [Double.nan,.infinity,-12.01,0.01] { #expect(!MasterLimiterSettings(ceilingDBTP:ceiling).isValid) }
    for release in [Double.nan,.infinity,9.99,1000.01] { #expect(!MasterLimiterSettings(releaseMS:release).isValid) }
}

@MainActor @Test func masterLimiterProjectPersistsMigratesAndUndoesWithoutChangingClips()throws {
    let clip=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Picture"))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Titles",kind:.title,clips:[clip])]))
    let limiter=MasterLimiterSettings(isEnabled:true,ceilingDBTP:-2,releaseMS:125)
    let changed=try MasterLimiterSettings.setting(limiter,in:original)
    #expect(changed.sequence.tracks==original.sequence.tracks)
    #expect(try ProjectDocument.decode(changed.encoded())==changed)
    let editor=ProjectEditor(document:original);try editor.perform(.replace(changed));editor.undo();#expect(editor.document==original)
    editor.redo();#expect(editor.document==changed)
    #expect(try MasterLimiterSettings.setting(nil,in:changed)==original)
    var legacy=original;legacy.version=19
    #expect(try ProjectDocument.decode(JSONEncoder().encode(legacy)).sequence.settings.masterLimiter==nil)
    var invalid=changed;invalid.sequence.settings.masterLimiter?.releaseMS = .nan
    #expect(throws:MasterLimiterError.invalidSettings){try invalid.validate()}
    var future=original;future.version=ProjectDocument.currentVersion+1
    #expect(throws:DocumentError.unsupportedVersion(future.version)){try ProjectDocument.decode(JSONEncoder().encode(future))}
}
