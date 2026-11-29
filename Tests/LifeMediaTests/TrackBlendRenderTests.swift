import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

private func blendImage(_ rgb: [Float], alpha: Float = 1, extent: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) -> CIImage {
    let values = [rgb[0] * alpha, rgb[1] * alpha, rgb[2] * alpha, alpha]
    let pixel = values.withUnsafeBytes {
        CIImage(bitmapData: Data($0), bytesPerRow: 16, size: CGSize(width: 1, height: 1),
                format: .RGBAf, colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB))
    }
    return pixel.clampedToExtent().cropped(to: extent)
}

private func blendPixel(_ image: CIImage, x: Int = 0, y: Int = 0) -> [Float] {
    let space = CGColorSpace(name: CGColorSpace.linearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
    var pixel = [Float](repeating: 0, count: 4)
    pixel.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 16,
                       bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf, colorSpace: space)
    }
    return pixel
}

private func expectedBlend(_ source: Float, _ background: Float, _ mode: TrackBlendMode) -> Float {
    switch mode {
    case .normal: return source
    case .multiply: return source * background
    case .screen: return source + background - source * background
    case .overlay: return background <= 0.5 ? 2 * source * background : 1 - 2 * (1 - source) * (1 - background)
    case .darken: return min(source, background)
    case .lighten: return max(source, background)
    case .difference: return abs(source - background)
    case .exclusion: return source + background - 2 * source * background
    case .softLight:
        if source <= 0.5 { return background - (1 - 2 * source) * background * (1 - background) }
        let d = background <= 0.25 ? ((16 * background - 12) * background + 4) * background : sqrt(background)
        return background + (2 * source - 1) * (d - background)
    case .hardLight: return source <= 0.5 ? 2 * source * background : 1 - 2 * (1 - source) * (1 - background)
    }
}

@Test func trackBlendModesMatchLinearReferenceAndComposePremultipliedAlpha() {
    let source: [Float] = [0.8, 0.4, 0.1], background: [Float] = [0.3, 0.6, 0.8]
    for mode in TrackBlendMode.allCases {
        let opaque = blendPixel(TrackBlendRenderer.composite(blendImage(source), over: blendImage(background), mode: mode))
        for channel in 0..<3 { #expect(abs(opaque[channel] - expectedBlend(source[channel], background[channel], mode)) < 0.0003) }
        #expect(abs(opaque[3] - 1) < 0.00001)
        let sourceAlpha: Float = 0.4, backgroundAlpha: Float = 0.7
        let result = blendPixel(TrackBlendRenderer.composite(blendImage(source, alpha: sourceAlpha),
            over: blendImage(background, alpha: backgroundAlpha), mode: mode))
        for channel in 0..<3 {
            let expected = (1 - sourceAlpha) * background[channel] * backgroundAlpha
                + (1 - backgroundAlpha) * source[channel] * sourceAlpha
                + sourceAlpha * backgroundAlpha * expectedBlend(source[channel], background[channel], mode)
            #expect(abs(result[channel] - expected) < 0.0003)
        }
        #expect(abs(result[3] - (sourceAlpha + backgroundAlpha - sourceAlpha * backgroundAlpha)) < 0.00001)
    }
}

@Test func trackBlendTransparentForegroundAndNormalBypassRetainBackgroundAndBoundExtent() {
    let extent = CGRect(x: 0, y: 0, width: 4, height: 3)
    let background = blendImage([0.2, 0.4, 0.6], alpha: 0.7, extent: extent)
    let transparent = blendImage([0, 0, 0], alpha: 0, extent: CGRect(x: -2, y: -2, width: 9, height: 9))
    for mode in TrackBlendMode.allCases {
        let result = TrackBlendRenderer.composite(transparent, over: background, mode: mode)
        #expect(result.extent == extent)
        let value = blendPixel(result), expected = blendPixel(background)
        for channel in 0..<4 { #expect(abs(value[channel] - expected[channel]) < 0.00001) }
    }
    let foreground = blendImage([0.6, 0.2, 0.7], alpha: 0.4, extent: extent)
    let before = blendPixel(foreground.composited(over: background))
    #expect(blendPixel(TrackBlendRenderer.composite(foreground, over: background, mode: nil)) == before)
    #expect(blendPixel(TrackBlendRenderer.composite(foreground, over: background, mode: .normal)) == before)
}

private func blendDecodedPixel(_ asset: AVAsset, composition: AVVideoComposition? = nil, time: CMTime) async throws -> [Float] {
    let tracks = try await asset.loadTracks(withMediaType: .video)
    let reader = try AVAssetReader(asset: asset)
    let output: AVAssetReaderOutput
    if let composition {
        let native = AVAssetReaderVideoCompositionOutput(videoTracks: tracks,
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        native.videoComposition = composition
        output = native
    } else {
        output = AVAssetReaderTrackOutput(track: try #require(tracks.first),
            outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    }
    reader.add(output)
    reader.timeRange = CMTimeRange(start: time, duration: CMTime(value: 1, timescale: 30))
    try #require(reader.startReading())
    defer { reader.cancelReading() }
    let sample = try #require(output.copyNextSampleBuffer())
    let buffer = try #require(CMSampleBufferGetImageBuffer(sample))
    // Native compositor output is Rec.709. Do not infer its transfer curve from
    // AVAssetImageGenerator CGImage output, which can carry a display profile.
    let image = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: CGColorSpace(name: CGColorSpace.itur_709)!])
    return blendPixel(image, x: 32, y: 32)
}

@MainActor @Test func trackBlendSavedNativePreviewAndExportAgreeAndTransitionPairBlendsOnce() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("life-blend-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let backgroundColor = RGBAColor(red: 0.6, green: 0.4, blue: 0.2)
    let leftColor = RGBAColor(red: 0.3, green: 0.8, blue: 0.5)
    let rightColor = RGBAColor(red: 0.9, green: 0.2, blue: 0.6)
    func shape(_ color: RGBAColor, start: RationalTime = .zero, duration: RationalTime = .init(value: 1, timescale: 1)) -> Clip {
        Clip(start: start, duration: duration, graphic: .shape(.init(kind: .rectangle,
            rect: .init(x: 0, y: 0, width: 1, height: 1), fill: color, strokeWidth: 0)))
    }
    let background = shape(backgroundColor, duration: .init(value: 2, timescale: 1))
    let left = shape(leftColor), right = shape(rightColor, start: .init(value: 1, timescale: 1))
    let pipeline = MediaPipeline()
    for mode in [TrackBlendMode.multiply, .screen, .difference] {
        var top = Track(name: "Blended pair", kind: .shape, clips: [left, right])
        top.blendMode = mode
        let transition = VideoTransition(kind: .crossDissolve, trackID: top.id, leftClipID: left.id,
            rightClipID: right.id, duration: .init(value: 1, timescale: 2))
        var document = ProjectDocument(sequence: .init(settings: .init(width: 64, height: 64), tracks: [
            .init(name: "Background", kind: .shape, clips: [background]), top]))
        document.sequence.transitions = [transition]
        #expect(TransitionResolver.resolve(transition, in: document) != nil)
        let package = folder.appendingPathComponent("Blend-\(mode.rawValue).lifeedit")
        try ProjectPackage.write(document, to: package)
        let reopened = try ProjectPackage.read(from: package)
        #expect(reopened == document)
        let prepared = try await pipeline.prepare(.init(document: reopened))
        let movie = folder.appendingPathComponent("Blend-\(mode.rawValue).mov")
        try await pipeline.export(.init(document: reopened), to: movie, options: .init(format: .proRes))
        // GraphicRenderer accepts device-RGB CGColors and draws into sRGB. Read
        // those actual inputs in linear space instead of assuming literal sRGB
        // triples; blending itself is checked against the independent formulas.
        let leftContent = try #require(left.graphic), rightContent = try #require(right.graphic)
        let backgroundContent = try #require(background.graphic)
        let sourceGraphic = try #require(GraphicRenderer.image(leftContent, size: CGSize(width:64,height:64)))
        let rightGraphic = try #require(GraphicRenderer.image(rightContent, size: CGSize(width:64,height:64)))
        let backgroundGraphic = try #require(GraphicRenderer.image(backgroundContent, size: CGSize(width:64,height:64)))
        for frame in [6, 30, 54] {
            let time = CMTime(value: Int64(frame), timescale: 30)
            let a = try await blendDecodedPixel(prepared.playerItem.asset, composition: prepared.playerItem.videoComposition, time: time)
            let b = try await blendDecodedPixel(AVURLAsset(url: movie), time: time)
            let l = blendPixel(sourceGraphic,x:32,y:32), r = blendPixel(rightGraphic,x:32,y:32), bottom = blendPixel(backgroundGraphic,x:32,y:32)
            let source = frame < 30 ? l : frame > 30 ? r : zip(l, r).map { ($0 + $1) / 2 }
            for channel in 0..<3 {
                #expect(abs(a[channel] - b[channel]) < 0.02)
                #expect(abs(a[channel] - expectedBlend(source[channel], bottom[channel], mode)) < 0.015)
            }
            #expect(a[3] > 0.99 && b[3] > 0.99)
        }
    }
}
