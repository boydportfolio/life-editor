import Foundation
import AppKit
import LifeCore
import LifeMedia

extension EditorStore {
    func exportCurrentFrame(){
        guard !exporting,!document.sequence.tracks.isEmpty else{return}
        let duration=document.sequence.duration,step=document.sequence.settings.frameRate.frameDuration
        guard duration > .zero else{return}
        let stamp=playheadTime < duration ? playheadTime:max(.zero,duration-step)
        let picker=NSSavePanel();picker.allowedContentTypes=[.png];picker.nameFieldStringValue=projectDisplayName+" Frame.png"
        guard picker.runModal() == .OK,let url=picker.url else{return}
        let snapshot=ProjectSnapshot(document:document)
        Task{
            do{try await media.exportStillFrame(snapshot,at:stamp,to:url)}
            catch{self.error=Self.message(error)}
        }
    }
}
