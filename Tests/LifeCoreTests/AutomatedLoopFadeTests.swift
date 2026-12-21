import Foundation
import Testing
import LifeCore

private func automatedLoopFixture() throws -> (ProjectDocument,Clip) {
    let source=MediaAsset(url:URL(fileURLWithPath:"/tmp/automated-loop.wav"),kind:.audio,duration:.init(value:8,timescale:1))
    let volume=AutomationEnvelope(baseValue:0.7,points:[
        .init(time:.zero,value:0.2),
        .init(time:.init(value:1,timescale:2),value:0.9,interpolation:.eased),
        .init(time:.init(value:1,timescale:1),value:0.4,interpolation:.hold),
        .init(time:.init(value:2,timescale:1),value:0.8)
    ],evaluationOffset:.init(value:1,timescale:4))
    let clip=Clip(assetID:source.id,start:.init(value:2,timescale:1),duration:.init(value:2,timescale:1),sourceStart:.init(value:1,timescale:1),volume:volume)
    let document=ProjectDocument(sequence:.init(tracks:[.init(name:"Audio",kind:.audio,clips:[clip])]),assets:[source])
    return (document,clip)
}

private func companionFixture() throws -> (ProjectDocument,Clip) {
    let (source,clip)=try automatedLoopFixture()
    let loop=try AudioLoopEditing.repeating(clipID:clip.id,count:3,crossfade:.init(value:1,timescale:2),in:source)
    var middle=loop.sequence.tracks.flatMap(\.clips).sorted{$0.start<$1.start}[1]
    middle.start = .init(value:2,timescale:1);middle.groupID=nil
    return (.init(sequence:.init(tracks:[.init(name:"Pass",kind:.audio,clips:[middle])]),assets:source.assets),middle)
}

@MainActor @Test func automatedLoopFadePreservesAuthoredVolumeAndPersistsUndoes()throws {
    let (original,clip)=try automatedLoopFixture()
    for curve in LoopCrossfade.allCases {
        let loop=try AudioLoopEditing.repeating(clipID:clip.id,count:3,crossfade:.init(value:1,timescale:2),curve:curve,in:original)
        let passes=loop.sequence.tracks.flatMap(\.clips).sorted{$0.start<$1.start}
        #expect(passes.allSatisfy{$0.volume==clip.volume && $0.loopFade?.baseValue==1})
        for pass in passes {
            let fade=try #require(pass.loopFade)
            for tick in 0..<20 {
                let local=RationalTime(value:Int64(tick),timescale:10)
                let entry=try #require(TimelineEvaluator.evaluate(.init(document:loop),at:pass.start+local).first{$0.clip.id==pass.id})
                #expect(abs(entry.volume-clip.volume.value(at:local)*fade.value(at:local))<1e-10)
            }
        }
        #expect(try ProjectDocument.decode(loop.encoded())==loop)
        let editor=ProjectEditor(document:original);try editor.perform(.replace(loop));editor.undo();#expect(editor.document==original)
        editor.redo();#expect(editor.document==loop)
    }
    let (document,faded)=try companionFixture()
    #expect(throws:AudioLoopError.existingLoopFade){try AudioLoopEditing.repeating(clipID:faded.id,count:2,crossfade:.zero,in:document)}
}

@MainActor @Test func automatedLoopFadeClocksFollowTrimSplitRetimeRollAndRipple()throws {
    let (document,clip)=try companionFixture(),fade=try #require(clip.loopFade)
    let editor=ProjectEditor(document:document)
    try editor.perform(.trim(clipID:clip.id,start:clip.start + .init(value:1,timescale:4),end:clip.end - .init(value:1,timescale:4)))
    let trimmed=editor.document.sequence.tracks[0].clips[0]
    for tick in 0...12 {
        let local=RationalTime(value:Int64(tick),timescale:10)
        #expect(trimmed.loopFade?.value(at:local)==fade.value(at:local + .init(value:1,timescale:4)))
    }
    editor.undo();#expect(editor.document==document)
    try editor.perform(.split(clipID:clip.id,at:clip.start + .init(value:1,timescale:1)))
    let right=editor.document.sequence.tracks[0].clips[1]
    #expect(right.loopFade?.evaluationOffset == .init(value:1,timescale:1))
    for tick in 0...10 {
        let local=RationalTime(value:Int64(tick),timescale:10)
        #expect(right.loopFade?.value(at:local)==fade.value(at:local + .init(value:1,timescale:1)))
    }
    try editor.perform(.roll(leftClipID:clip.id,rightClipID:right.id,to:clip.start + .init(value:5,timescale:4)))
    #expect(editor.document.sequence.tracks[0].clips[1].loopFade?.evaluationOffset == .init(value:5,timescale:4))
    editor.undo();editor.undo();#expect(editor.document==document)
    try editor.perform(.retime(clipID:clip.id,speed:2,preservesPitch:true))
    let fast=editor.document.sequence.tracks[0].clips[0]
    for tick in 0...10 {
        let local=RationalTime(value:Int64(tick),timescale:10)
        #expect(fast.loopFade?.value(at:local)==fade.value(at:local.scaled(by:2)))
    }
    editor.undo();#expect(editor.document==document)
    let ripple=try SpliceEditing.proposal(for:.rippleTrim(clipID:clip.id,start:clip.start + .init(value:1,timescale:4),end:clip.end),in:document)
    #expect(ripple.document.sequence.tracks[0].clips[0].loopFade?.evaluationOffset == .init(value:1,timescale:4))
    let inserted=try SpliceEditing.proposal(for:.insertCopies(clipIDs:[clip.id],at:clip.start + .init(value:1,timescale:1)),in:document)
    let pieces=inserted.document.sequence.tracks[0].clips.sorted{$0.start<$1.start}
    #expect(pieces.count==3 && pieces[2].loopFade?.evaluationOffset == .init(value:1,timescale:1))
    let copy=try TrackDuplication.duplicating(trackID:document.sequence.tracks[0].id,in:document)
    let copiedFade=try #require(copy.sequence.tracks[1].clips[0].loopFade)
    #expect(Set(copiedFade.points.map(\.id)).isDisjoint(with:fade.points.map(\.id)))
    for tick in 0...20 {let local=RationalTime(value:Int64(tick),timescale:10);#expect(copiedFade.value(at:local)==fade.value(at:local))}
}

@Test func automatedLoopFadeValidatesBoundsAndLegacyNeutralMigration()throws {
    let (document,clip)=try companionFixture()
    try document.validate()
    for kind in [TrackKind.video,.title,.adjustment] {
        var invalid=document;invalid.sequence.tracks[0].kind=kind
        #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    }
    for value in [-1.0,1.1,Double.nan,Double.infinity] {
        var invalid=document;invalid.sequence.tracks[0].clips[0].loopFade?.baseValue=value
        #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    }
    for value in [-0.1,1.1,Double.nan] {
        var invalid=document;invalid.sequence.tracks[0].clips[0].loopFade?.points[0].value=value
        #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    }
    var invalid=document;invalid.sequence.tracks[0].clips[0].loopFade?.points=[]
    #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    invalid=document;invalid.sequence.tracks[0].clips[0].loopFade?.points.reverse()
    #expect(throws:DocumentError.invalidTiming){try invalid.validate()}
    var legacy=document;legacy.version=17;legacy.sequence.tracks[0].clips[0].loopFade=nil
    let migrated=try ProjectDocument.decode(JSONEncoder().encode(legacy))
    #expect(migrated.version==ProjectDocument.currentVersion && migrated.sequence.tracks[0].clips[0].loopFade==nil)
    #expect(migrated.sequence.tracks[0].clips[0].volume==clip.volume)
    let isolated=try AudioSourceIsolation.document(assetID:clip.assetID!,start:clip.sourceStart,duration:clip.duration,in:document)
    #expect(isolated.sequence.tracks[0].clips[0].loopFade==nil)
}
