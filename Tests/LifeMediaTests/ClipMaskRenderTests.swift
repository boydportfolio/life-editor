import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

private func maskPixel(_ image: CIImage, x: Int, y: Int) -> [Float] {
    let space = CGColorSpace(name: CGColorSpace.linearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
    var pixel = [Float](repeating: 0, count: 4)
    pixel.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 16,
                       bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf, colorSpace: space)
    }
    return pixel
}

@Test func clipMaskRectangleUsesTopLeftCanvasCoordinatesWithoutGrowingOrLosingAlpha() {
    let canvas = CGRect(x: 0, y: 0, width: 120, height: 60)
    let image = CIImage(color: CIColor(red: 1, green: 0.5, blue: 0.25, alpha: 0.5)).cropped(to: canvas)
    let mask = ClipMask(shape: .rectangle, x: 0.1, y: 0.1, width: 0.3, height: 0.4)
    let result = ClipMaskRenderer.apply(mask, to: image, canvas: canvas)
    #expect(result.extent == image.extent)
    #expect(abs(maskPixel(result, x: 24, y: 45)[3] - 0.5) < 0.0001)
    #expect(maskPixel(result, x: 24, y: 15)[3] == 0)
    #expect(maskPixel(result, x: 90, y: 45)[3] == 0)
    let full = ClipMask(shape: .rectangle, x: 0, y: 0, width: 1, height: 1)
    for point in [(0, 0), (119, 59), (60, 30)] {
        #expect(maskPixel(ClipMaskRenderer.apply(full, to: image, canvas: canvas), x: point.0, y: point.1)
                == maskPixel(image, x: point.0, y: point.1))
    }
    #expect(ClipMaskRenderer.apply(nil, to: image, canvas: canvas) === image)
    var invalid = mask; invalid.width = .nan
    #expect(ClipMaskRenderer.apply(invalid, to: image, canvas: canvas) === image)
}

@Test func clipMaskEllipseFeatherAndInversionComplementPremultipliedCoverage() {
    let canvas = CGRect(x: 0, y: 0, width: 120, height: 60)
    let image = CIImage(color: CIColor(red: 1, green: 0.5, blue: 0.25, alpha: 0.5)).cropped(to: canvas)
    let mask = ClipMask(shape: .ellipse, x: 0.25, y: 0.25, width: 0.5, height: 0.5, feather: 0.2)
    var inverse = mask; inverse.inverted = true
    let normal = ClipMaskRenderer.apply(mask, to: image, canvas: canvas)
    let inverted = ClipMaskRenderer.apply(inverse, to: image, canvas: canvas)
    #expect(normal.extent == canvas && inverted.extent == canvas)
    #expect(abs(maskPixel(normal, x: 60, y: 30)[3] - 0.5) < 0.0001)
    #expect(maskPixel(normal, x: 5, y: 5)[3] == 0)
    var hard = mask; hard.feather = 0
    let antialiased = maskPixel(ClipMaskRenderer.apply(hard, to: image, canvas: canvas), x: 89, y: 32)
    #expect(antialiased[3] > 0 && antialiased[3] < 0.5)
    let edge = maskPixel(normal, x: 89, y: 30)
    #expect(edge[3] > 0.1 && edge[3] < 0.4)
    for point in [(60, 30), (5, 5), (89, 30), (35, 39)] {
        let a = maskPixel(normal, x: point.0, y: point.1)
        let b = maskPixel(inverted, x: point.0, y: point.1)
        let source = maskPixel(image, x: point.0, y: point.1)
        for channel in 0..<4 { #expect(abs(a[channel] + b[channel] - source[channel]) < 0.0001) }
    }
}

@MainActor @Test func clipMaskSavedNativePreviewAndExportRevealLowerLayersAndFollowTransform() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("life-mask-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let duration = RationalTime(value: 1, timescale: 1)
    let background = Clip(duration: duration, graphic: .shape(.init(kind: .rectangle,
        rect: .init(x: 0, y: 0, width: 1, height: 1), fill: .init(red: 0, green: 0, blue: 1), strokeWidth: 0)))
    var foreground = Clip(duration: duration, graphic: .shape(.init(kind: .rectangle,
        rect: .init(x: 0, y: 0, width: 1, height: 1), fill: .init(red: 1, green: 0, blue: 0), strokeWidth: 0)))
    foreground.visual = .init(x: 0.65, y: 0.5)
    foreground.mask = ClipMask(shape: .ellipse, x: 0.1, y: 0.1, width: 0.3, height: 0.35, feather: 0.06)
    let pipeline = MediaPipeline(), time = CMTime(value: 1, timescale: 2)
    for inverted in [false, true] {
        foreground.mask?.inverted = inverted
        let document = ProjectDocument(sequence: .init(settings: .init(width: 96, height: 64), tracks: [
            .init(name: "Blue", kind: .shape, clips: [background]),
            .init(name: "Masked red", kind: .shape, clips: [foreground])]))
        let package = folder.appendingPathComponent("Mask-\(inverted).lifeedit")
        try ProjectPackage.write(document, to: package)
        let reopened = try ProjectPackage.read(from: package)
        #expect(reopened == document)
        let prepared = try await pipeline.prepare(.init(document: reopened))
        let preview = AVAssetImageGenerator(asset: prepared.playerItem.asset)
        preview.videoComposition = prepared.playerItem.videoComposition
        let previewImage = CIImage(cgImage: try await preview.image(at: time).image)
        let movie = folder.appendingPathComponent("Mask-\(inverted).mov")
        try await pipeline.export(.init(document: reopened), to: movie, options: .init(format: .proRes))
        let exported = CIImage(cgImage: try await AVAssetImageGenerator(asset: AVURLAsset(url: movie)).image(at: time).image)
        for point in [(38, 46), (70, 10), (52, 46)] {
            let a = maskPixel(previewImage, x: point.0, y: point.1)
            let b = maskPixel(exported, x: point.0, y: point.1)
            for channel in 0..<4 { #expect(abs(a[channel] - b[channel]) < 0.08) }
        }
        let inside = maskPixel(previewImage, x: 38, y: 46)
        let outside = maskPixel(previewImage, x: 70, y: 10)
        #expect(inverted ? inside[2] > 0.9 : inside[0] > 0.9)
        #expect(inverted ? outside[0] > 0.9 : outside[2] > 0.9)
        let feathered = maskPixel(previewImage, x: 52, y: 46)
        #expect(feathered[0] > 0.02 && feathered[2] > 0.02)
    }
}
