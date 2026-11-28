import Foundation
@preconcurrency import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import LifeCore

private struct ImmutableFrame:@unchecked Sendable {let image:CGImage}
private final class FrameGenerationCancellation:@unchecked Sendable {
    let generator:AVAssetImageGenerator
    init(_ generator:AVAssetImageGenerator){self.generator=generator}
    func cancel(){generator.cancelAllCGImageGeneration()}
}

extension MediaPipeline {
    /// Composited project pixels at full quality. Viewer guides, monitor volume
    /// and angle auditions are never included in the immutable render snapshot.
    public func exportStillFrame(_ snapshot:ProjectSnapshot,at time:RationalTime,to destination:URL)async throws {
        try await ExportAdmission.shared.acquire()
        do {
            try await renderStillFrame(snapshot,at:time,to:destination)
            await ExportAdmission.shared.release()
        }catch{await ExportAdmission.shared.release();throw error}
    }
    private func renderStillFrame(_ snapshot:ProjectSnapshot,at time:RationalTime,to destination:URL)async throws {
        try Task.checkCancellation()
        try snapshot.document.validate()
        guard destination.isFileURL,time >= .zero,time < snapshot.document.sequence.duration,
              time.timescale<=Int64(Int32.max) else{throw MediaError.invalidRange("Still frame")}
        let canonical=destination.standardizedFileURL.resolvingSymlinksInPath()
        guard !snapshot.document.assets.contains(where:{$0.url.standardizedFileURL.resolvingSymlinksInPath()==canonical || $0.preparedURL?.standardizedFileURL.resolvingSymlinksInPath()==canonical}) else{throw MediaError.protectsOriginal}
        let playback=try await prepare(snapshot,useProxies:false)
        let generator=AVAssetImageGenerator(asset:playback.playerItem.asset)
        generator.videoComposition=playback.playerItem.videoComposition
        generator.requestedTimeToleranceBefore = .zero;generator.requestedTimeToleranceAfter = .zero
        let cancellation=FrameGenerationCancellation(generator)
        let frame=try await withTaskCancellationHandler {
            try await generator.image(at:time.cmTime).image
        }onCancel:{cancellation.cancel()}
        try Task.checkCancellation()
        let temporary=destination.deletingLastPathComponent().appendingPathComponent(".life-frame-"+UUID().uuidString+".png")
        defer{try? FileManager.default.removeItem(at:temporary)}
        let immutable=ImmutableFrame(image:frame),worker=BlockingIOWorker(label:"life.frame-export.png")
        try await worker.run {
            guard let encoder=CGImageDestinationCreateWithURL(temporary as CFURL,UTType.png.identifier as CFString,1,nil) else{throw MediaError.exportUnavailable}
            CGImageDestinationAddImage(encoder,immutable.image,nil)
            guard CGImageDestinationFinalize(encoder) else{throw MediaError.exportUnavailable}
        }
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath:destination.path){_ = try FileManager.default.replaceItemAt(destination,withItemAt:temporary)}
        else{try FileManager.default.moveItem(at:temporary,to:destination)}
        withExtendedLifetime(playback){}
    }
}
