import Testing
import AppKit
import SwiftUI
import LifeCore
import Combine
@testable import LifeEditor

private func pgTime(_ value:Int64,_ scale:Int64=1)->RationalTime{.init(value:value,timescale:scale)}
@MainActor private func graphFixture()->(EditorStore,PropertyAnimation) {
    let curve=PropertyAnimation(property:.titleSize,points:[
        .init(time:pgTime(0),value:20),.init(time:pgTime(2),value:40,interpolation:.eased),
        .init(time:pgTime(4),value:80,interpolation:.hold),.init(time:pgTime(6),value:90),
        .init(time:pgTime(8),value:100)],evaluationOffset:pgTime(2),timeScale:pgTime(2))
    let clip=Clip(name:"Title",start:pgTime(3),duration:pgTime(2),title:.init(text:"Keep words"),propertyAnimations:[curve])
    let store=EditorStore();store.replace(.init(sequence:.init(tracks:[.init(name:"Titles",kind:.title,clips:[clip])])));store.selection=clip.id
    return(store,curve)
}

@MainActor @Test func propertyGraphMovesVisibleGroupsInExactRetimedSourceClockAndUndoes()throws {
    let (store,curve)=graphFixture(),baseline=store.document,clip=try #require(store.selectedClip)
    let selected:Set<UUID>=[curve.points[1].id,curve.points[2].id]
    let proposal=try store.proposePropertyGraphEdit(curve,ids:selected,timeDelta:pgTime(1,4),valueDelta:5)
    #expect(store.document==baseline)
    let edited=try #require(proposal.document.sequence.tracks[0].clips[0].propertyAnimations?.first)
    #expect(edited.points[1].time==pgTime(5,2));#expect(edited.points[2].time==pgTime(9,2))
    #expect(edited.points[1].value==45 && edited.points[2].value==85)
    #expect(edited.points[1].interpolation == .eased && edited.points[2].interpolation == .hold)
    #expect(edited.points[0]==curve.points[0] && edited.points[4]==curve.points[4]) // Hidden keys unchanged.
    #expect(edited.evaluationOffset==curve.evaluationOffset && edited.timeScale==curve.timeScale)
    #expect(try edited.localTime(for:edited.points[1])==pgTime(1,4))
    #expect(store.commitPropertyGraphEdit(proposal))
    let final=store.document;#expect(store.selectedClip?.title==clip.title)
    #expect(try ProjectDocument.decode(final.encoded())==final)
    store.undo();#expect(store.document==baseline);store.redo();#expect(store.document==final)
}

@MainActor @Test func propertyGraphRejectsHiddenSelectionCrossingsBoundsLocksAndStaleCandidates()throws {
    let (store,curve)=graphFixture(),baseline=store.document
    #expect(throws:PropertyGraphError.selection){try store.proposePropertyGraphEdit(curve,ids:[curve.points[0].id],timeDelta:.zero,valueDelta:0)}
    #expect(throws:PropertyGraphError.collision){try store.proposePropertyGraphEdit(curve,ids:[curve.points[1].id],timeDelta:pgTime(1),valueDelta:0)}
    #expect(throws:PropertyGraphError.bounds){try store.proposePropertyGraphEdit(curve,ids:[curve.points[1].id],timeDelta:pgTime(-1),valueDelta:0)}
    #expect(throws:PropertyGraphError.bounds){try store.proposePropertyGraphEdit(curve,ids:[curve.points[1].id],timeDelta:.zero,valueDelta:5000)}
    #expect(store.document==baseline)
    let pending=try store.proposePropertyGraphEdit(curve,ids:[curve.points[2].id],timeDelta:pgTime(1,4),valueDelta:5)
    // Discarding a local proposal is cancellation: there was never a document edit.
    #expect(store.document==baseline)
    store.toggleTrack(baseline.sequence.tracks[0].id,property:"lock")
    let locked=store.document
    #expect(!store.commitPropertyGraphEdit(pending));#expect(store.document==locked)
    #expect(throws:(any Error).self){try store.proposePropertyGraphEdit(curve,ids:[curve.points[2].id],timeDelta:.zero,valueDelta:1)}
    store.undo();store.selection=nil
    #expect(!store.commitPropertyGraphEdit(pending));#expect(store.document==baseline)
}

@MainActor @Test func propertyGraphCanRebaseNegativeContentClockWithoutChangingOtherKeys()throws {
    let curve=PropertyAnimation(property:.textAlpha,points:[.init(time:pgTime(0),value:0.2),.init(time:pgTime(1),value:0.7)],evaluationOffset:pgTime(-1))
    let clip=Clip(duration:pgTime(4),title:.init(text:"Clock"),propertyAnimations:[curve])
    let baseline=ProjectDocument(sequence:.init(tracks:[.init(name:"Text",kind:.title,clips:[clip])]))
    let proposal=try PropertyGraphEditing.moving(target:curve,ids:[curve.points[0].id],timeDelta:pgTime(-1,2),valueDelta:0.1,clipID:clip.id,in:baseline)
    let result=try #require(proposal.document.sequence.tracks[0].clips[0].propertyAnimations?.first)
    #expect(try result.localTime(for:result.points[0])==pgTime(1,2))
    #expect(try result.localTime(for:result.points[1])==pgTime(2))
    #expect(result.points[1].value==curve.points[1].value)
    #expect(result.points[0].time == .zero)
    #expect(result.evaluationOffset==pgTime(-1,2))
}

@MainActor @Test func propertyGraphGroupInterpolationPublishesOneEditAndPreservesHiddenKeys()throws {
    let (store,curve)=graphFixture(),baseline=store.document
    var publications=0
    let observation=store.$document.dropFirst().sink{_ in publications+=1}
    #expect(store.setPropertyGraphInterpolation(curve,ids:[curve.points[1].id,curve.points[2].id],mode:.linear))
    #expect(publications==1)
    let edited=try #require(store.selectedClip?.propertyAnimations?.first)
    #expect(edited.points[1].interpolation == .linear && edited.points[2].interpolation == .linear)
    #expect(edited.points[0]==curve.points[0] && edited.points[4]==curve.points[4])
    store.undo();#expect(store.document==baseline)
    withExtendedLifetime(observation){}
}

@MainActor @Test func propertyCurveGraphRendersBoundedPopoverAndGeometryMapsValues()throws {
    _ = NSApplication.shared
    let (store,curve)=graphFixture(),clip=try #require(store.selectedClip)
    let domain=PropertyCurveGeometry.visibleDomain(curve:curve,clip:clip)
    #expect(domain.lowerBound<=40 && domain.upperBound>=90)
    let coordinates=PropertyCurveGeometry(size:.init(width:492,height:220),duration:2,values:0...100)
    let origin=coordinates.position(time:0,value:0),end=coordinates.position(time:2,value:100)
    #expect(origin.x==coordinates.plot.minX && origin.y==coordinates.plot.maxY)
    #expect(end.x==coordinates.plot.maxX && end.y==coordinates.plot.minY)
    let delta=coordinates.deltas(.init(width:coordinates.plot.width/2,height:-coordinates.plot.height/4))
    #expect(delta.seconds==1 && delta.value==25)
    #expect(throws:PropertyGraphError.self){try PropertyCurveGeometry.clock(.infinity)}
    let host=NSHostingView(rootView:PropertyCurveGraph(store:store,target:curve,selectedIDs:.constant([curve.points[2].id])))
    host.frame=NSRect(x:0,y:0,width:520,height:330)
    let window=NSWindow(contentRect:host.frame,styleMask:[.titled],backing:.buffered,defer:false);window.contentView=host
    defer{window.orderOut(nil)}
    host.layoutSubtreeIfNeeded()
    let bitmap=try #require(host.bitmapImageRepForCachingDisplay(in:host.bounds));host.cacheDisplay(in:host.bounds,to:bitmap)
    #expect(bitmap.pixelsWide>=520 && bitmap.pixelsHigh>=330)
    #expect(store.document.sequence.tracks[0].clips[0]==clip)
}
