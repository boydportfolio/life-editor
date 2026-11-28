import Foundation
import Testing
import LifeCore

@MainActor @Test func masterGainPersistsMigratesAndUndoesWithoutEditingClips()throws {
    let clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Picture"))
    let original=ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip])]))
    let result=try MasterAudio.settingGain(-6,in:original)
    #expect(result.sequence.tracks==original.sequence.tracks)
    #expect(abs(MasterAudio.linearGain(in:result.sequence.settings)-pow(10,-6.0/20))<0.000001)
    #expect(try ProjectDocument.decode(result.encoded())==result)
    let editor=ProjectEditor(document:original);try editor.perform(.replace(result));editor.undo();#expect(editor.document==original);editor.redo();#expect(editor.document==result)
    #expect(try MasterAudio.settingGain(0,in:result).sequence.settings.masterGainDB==nil)
    var json=try #require(JSONSerialization.jsonObject(with:original.encoded()) as? [String:Any])
    json["version"]=12
    let migrated=try ProjectDocument.decode(JSONSerialization.data(withJSONObject:json))
    #expect(migrated.version==ProjectDocument.currentVersion && migrated.sequence.settings.masterGainDB==nil)
    #expect(ProjectDocument.currentVersion>=13)
    for invalid in [Double.nan,Double.infinity,-60.01,0.01] {
        #expect(throws:MasterAudioError.invalidGain){try MasterAudio.settingGain(invalid,in:original)}
    }
}

@Test func masterLoudnessProposalSeparatesTargetGainRangeAndSampleHeadroom()throws {
    let measured=AudioMeasurement(peakDBFS:-3,rmsDBFS:-14,loudnessLUFS:-14,sampleCount:48000)
    let quiet=try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:0,targetLUFS:-20)
    #expect(quiet.resultingGainDB == -6 && quiet.gainAdjustmentDB == -6)
    #expect(quiet.expectedLUFS == -20 && quiet.expectedPeakDBFS == -9)
    #expect(!quiet.limitedByGainRange && !quiet.limitedByPeak)
    let boost=try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:0,targetLUFS:-9,preserveHeadroom:false)
    #expect(boost.resultingGainDB==0 && boost.limitedByGainRange)
    #expect(boost.expectedLUFS == -14)
    let restore=try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:-12,targetLUFS:-9,preserveHeadroom:false)
    #expect(restore.resultingGainDB == -7 && restore.expectedLUFS == -9)
    let clipped=AudioMeasurement(peakDBFS:4,rmsDBFS:-10,loudnessLUFS:-14,sampleCount:48000)
    let protected=try MasterAudio.loudnessSuggestion(measurement:clipped,currentGainDB:0,targetLUFS:-14,preserveHeadroom:true,peakCeilingDBFS:-1)
    #expect(protected.resultingGainDB == -5 && protected.expectedPeakDBFS == -1)
    #expect(protected.limitedByPeak && protected.expectedLUFS == -19)
    let unchecked=try MasterAudio.loudnessSuggestion(measurement:clipped,currentGainDB:0,targetLUFS:-14,preserveHeadroom:false)
    #expect(unchecked.resultingGainDB==0 && unchecked.expectedPeakDBFS==4 && unchecked.peakCeilingDBFS==nil)
    for target in [Double.nan,Double.infinity,-50,0] {
        #expect(throws:MasterAudioError.invalidTarget){try MasterAudio.loudnessSuggestion(measurement:measured,currentGainDB:0,targetLUFS:target)}
    }
    #expect(throws:MasterAudioError.silentMix){try MasterAudio.loudnessSuggestion(measurement:.init(peakDBFS:-.infinity,rmsDBFS:-.infinity,loudnessLUFS:-.infinity,sampleCount:48000),currentGainDB:0)}
    #expect(throws:MasterAudioError.silentMix){try MasterAudio.loudnessSuggestion(measurement:.init(peakDBFS:-10,rmsDBFS:-20,sampleCount:48000),currentGainDB:0)}
}
