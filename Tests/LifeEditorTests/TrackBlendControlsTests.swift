import Testing
import AppKit
import SwiftUI
import LifeCore
@testable import LifeEditor

@MainActor @Test func trackBlendControlsPersistUndoAndRespectLocksAndKinds()throws {
    let store=EditorStore(),clip=Clip(duration:.init(value:2,timescale:1),title:.init(text:"Layer"))
    let track=Track(name:"Title",kind:.title,clips:[clip]),initial=ProjectDocument(sequence:.init(tracks:[]))
    var original=initial;original.sequence.tracks=[track]
    store.replace(original);store.selection=clip.id
    store.setTrackBlendMode(.multiply,trackID:track.id)
    let blended=store.document
    #expect(blended.sequence.tracks[0].blendMode == .multiply)
    #expect(try ProjectDocument.decode(blended.encoded())==blended)
    store.undo();#expect(store.document==original);store.redo();#expect(store.document==blended)
    store.setTrackBlendMode(.normal,trackID:track.id);#expect(store.document.sequence.tracks[0].blendMode==nil)
    var locked=blended;locked.sequence.tracks[0].isLocked=true;store.replace(locked)
    store.setTrackBlendMode(.screen,trackID:track.id);#expect(store.document==locked)
    for kind in [TrackKind.audio,.adjustment] {
        let unsupported=Track(name:"Unsupported",kind:kind)
        let project=ProjectDocument(sequence:.init(tracks:[unsupported]));store.replace(project)
        store.setTrackBlendMode(.screen,trackID:unsupported.id);#expect(store.document==project)
    }
}

@MainActor @Test func trackBlendPickerFitsCompactTrackInspector() {
    _=NSApplication.shared
    let store=EditorStore(),clip=Clip(duration:.init(value:1,timescale:1),title:.init(text:"Layer"))
    store.replace(ProjectDocument(sequence:.init(tracks:[.init(name:"Title",kind:.title,clips:[clip],blendMode:.screen)])));store.selection=clip.id
    let host=NSHostingView(rootView:TrackControls(store:store,expanded:true).frame(width:228));host.frame=NSRect(x:0,y:0,width:228,height:400);host.layoutSubtreeIfNeeded()
    #expect(host.fittingSize.width<=228)
}
