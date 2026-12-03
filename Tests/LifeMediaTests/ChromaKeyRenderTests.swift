import Testing
@preconcurrency import AVFoundation
import CoreImage
import LifeCore
@testable import LifeMedia

private func keyImage(_ rgb: [Float], alpha: Float = 1) -> CIImage {
    let values = [rgb[0] * alpha, rgb[1] * alpha, rgb[2] * alpha, alpha]
    return values.withUnsafeBytes {
        CIImage(bitmapData: Data($0), bytesPerRow: 16, size: CGSize(width: 1, height: 1),
                format: .RGBAf, colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB))
    }
}

private func keyPixel(_ image: CIImage, x: Int = 0, y: Int = 0) -> [Float] {
    let space = CGColorSpace(name: CGColorSpace.linearSRGB)!
    let context = CIContext(options: [.workingColorSpace: space, .outputColorSpace: space])
    var pixel = [Float](repeating: 0, count: 4)
    pixel.withUnsafeMutableBytes {
        context.render(image, toBitmap: $0.baseAddress!, rowBytes: 16,
                       bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBAf, colorSpace: space)
    }
    return pixel
}

@Test func chromaKeyRemovesOnlySelectedDominantColorAndProtectsNeutralsBlackAndAlpha() {
    for color in [ChromaKeySettings.KeyColor.green, .blue] {
        let settings = ChromaKeySettings(color: color)
        let screen: [Float] = color == .green ? [0, 1, 0] : [0, 0, 1]
        let opposite: [Float] = color == .green ? [0, 0, 1] : [0, 1, 0]
        let keyed = ChromaKeyRenderer.apply(settings, to: keyImage(screen, alpha: 0.6))
        #expect(keyPixel(keyed) == [0, 0, 0, 0])
        var exact = settings; exact.tolerance = 0; exact.softness = 0
        #expect(keyPixel(ChromaKeyRenderer.apply(exact, to: keyImage(screen)))[3] == 0)
        let subjects: [[Float]] = [[1, 0, 0], [1, 1, 1], [0.2, 0.2, 0.2], [0, 0, 0], opposite]
        for subject in subjects {
            let image = keyImage(subject, alpha: 0.6)
            var broad = settings; broad.tolerance = 1; broad.softness = 1
            let source = keyPixel(image), result = keyPixel(ChromaKeyRenderer.apply(broad, to: image))
            for channel in 0..<4 { #expect(abs(result[channel] - source[channel]) < 0.00001) }
        }
        let clear = keyImage(screen, alpha: 0)
        #expect(keyPixel(ChromaKeyRenderer.apply(settings, to: clear)) == [0, 0, 0, 0])
    }
}

@Test func chromaKeySoftMatteAndSpillAreBoundedAndBypassPreservesInput() {
    let image = keyImage([0.05, 1, 0.05], alpha: 0.6)
    var settings = ChromaKeySettings(tolerance: 0.05, softness: 0.15, spill: 0)
    let noSpill = ChromaKeyRenderer.apply(settings, to: image)
    #expect(noSpill.extent == image.extent)
    let a = keyPixel(noSpill)
    #expect(a[3] > 0.05 && a[3] < 0.55)
    settings.spill = 1
    let b = keyPixel(ChromaKeyRenderer.apply(settings, to: image))
    #expect(abs(a[3] - b[3]) < 0.00001 && b[1] < a[1])
    #expect(abs(a[0] - b[0]) < 0.00001 && abs(a[2] - b[2]) < 0.00001)
    #expect(b.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 0.6 })
    settings.isEnabled = false
    #expect(ChromaKeyRenderer.apply(settings, to: image) === image)
    #expect(ChromaKeyRenderer.apply(nil, to: image) === image)
    settings.isEnabled = true; settings.tolerance = .nan
    #expect(ChromaKeyRenderer.apply(settings, to: image) === image)
}

@MainActor @Test func chromaKeySavedNativePreviewAndExportAgreeWithMaskAndLowerLayers() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("life-key-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let duration = RationalTime(value: 1, timescale: 1)
    let background = Clip(duration: duration, graphic: .shape(.init(kind: .rectangle,
        rect: .init(x: 0, y: 0, width: 1, height: 1), fill: .init(red: 1, green: 1, blue: 0), strokeWidth: 0)))
    let pipeline = MediaPipeline(), time = CMTime(value: 1, timescale: 2)
    for color in ChromaKeySettings.KeyColor.allCases {
        let source = folder.appendingPathComponent("Screen-\(color.rawValue).png")
        let custom = RGBAColor(red: 0.7, green: 0.1, blue: 0.8)
        let screenColor: CIColor
        switch color {
        case .green: screenColor = CIColor(red: 0, green: 1, blue: 0)
        case .blue: screenColor = CIColor(red: 0, green: 0, blue: 1)
        case .custom: screenColor = CIColor(red: custom.red, green: custom.green, blue: custom.blue)
        }
        let screen = CIImage(color: screenColor).cropped(to: CGRect(x: 0, y: 0, width: 96, height: 64))
        let subject = CIImage(color: CIColor(red: 1, green: 0, blue: 0)).cropped(to: CGRect(x: 48, y: 0, width: 48, height: 64))
        try CIContext().writePNGRepresentation(of: subject.composited(over: screen), to: source, format: .RGBA8,
                                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        let asset = MediaAsset(url: source, kind: .image, duration: duration)
        var foreground = Clip(assetID: asset.id, duration: duration)
        foreground.chromaKey = ChromaKeySettings(color: color, customColor: color == .custom ? custom : nil)
        foreground.mask = ClipMask(shape: .rectangle, x: 0.1, y: 0.1, width: 0.8, height: 0.8)
        let document = ProjectDocument(sequence: .init(settings: .init(width: 96, height: 64), tracks: [
            .init(name: "Yellow", kind: .shape, clips: [background]),
            .init(name: "Keyed screen", kind: .image, clips: [foreground])]), assets: [asset])
        let package = folder.appendingPathComponent("Key-\(color.rawValue).lifeedit")
        try ProjectPackage.write(document, to: package)
        let reopened = try ProjectPackage.read(from: package)
        #expect(reopened == document)
        let prepared = try await pipeline.prepare(.init(document: reopened))
        let preview = AVAssetImageGenerator(asset: prepared.playerItem.asset)
        preview.videoComposition = prepared.playerItem.videoComposition
        let previewImage = CIImage(cgImage: try await preview.image(at: time).image)
        let movie = folder.appendingPathComponent("Key-\(color.rawValue).mov")
        try await pipeline.export(.init(document: reopened), to: movie, options: .init(format: .proRes))
        let exported = CIImage(cgImage: try await AVAssetImageGenerator(asset: AVURLAsset(url: movie)).image(at: time).image)
        for point in [(24, 32), (72, 32), (92, 32)] {
            let a = keyPixel(previewImage, x: point.0, y: point.1)
            let b = keyPixel(exported, x: point.0, y: point.1)
            for channel in 0..<4 { #expect(abs(a[channel] - b[channel]) < 0.08) }
        }
        for point in [(24, 32), (92, 32)] {
            let background = keyPixel(previewImage, x: point.0, y: point.1)
            #expect(background[0] > 0.9 && background[1] > 0.9 && background[2] < 0.05)
        }
        let subjectPixel = keyPixel(previewImage, x: 72, y: 32)
        #expect(subjectPixel[0] > 0.9 && subjectPixel[1] < 0.05 && subjectPixel[2] < 0.05)
    }
}

@Test func customChromaKeyUsesLinearSampleProtectsNeutralsAndDesaturatesSpill() {
    let sample=RGBAColor(red:0.7,green:0.1,blue:0.8)
    let linear=[sample.red,sample.green,sample.blue].map(WhiteBalance.linear).map(Float.init)
    var settings=ChromaKeySettings(color:.custom,tolerance:0.01,softness:0.1,spill:0,customColor:sample)
    #expect(keyPixel(ChromaKeyRenderer.apply(settings,to:keyImage(linear,alpha:0.6))) == [0,0,0,0])
    for neutral in [[Float](repeating:0,count:3),[Float](repeating:0.3,count:3),[Float](repeating:1,count:3),[0,1,0]] {
        var broad=settings;broad.tolerance=1;broad.softness=1
        let image=keyImage(neutral,alpha:0.6)
        let actual=keyPixel(ChromaKeyRenderer.apply(broad,to:image)),expected=keyPixel(image)
        for channel in 0..<4 {#expect(abs(actual[channel]-expected[channel])<0.00001)}
    }
    // A near-key edge retains partial alpha. Spill moves its color toward gray
    // without changing the matte or creating negative/NaN premultiplied samples.
    let edge=keyImage([linear[0]+0.02,linear[1]+0.05,linear[2]],alpha:0.6)
    let original=keyPixel(ChromaKeyRenderer.apply(settings,to:edge))
    #expect(original[3]>0 && original[3]<0.6)
    settings.spill=1
    let suppressed=keyPixel(ChromaKeyRenderer.apply(settings,to:edge))
    #expect(abs(original[3]-suppressed[3])<0.00001)
    let before=original.prefix(3).max()!-original.prefix(3).min()!
    let after=suppressed.prefix(3).max()!-suppressed.prefix(3).min()!
    #expect(after<before)
    #expect(suppressed.allSatisfy{$0.isFinite && $0>=0})
    let sumBefore=original.prefix(3).reduce(0,+),sumAfter=suppressed.prefix(3).reduce(0,+)
    #expect(abs(sumBefore-sumAfter)<0.00001)
    settings.isEnabled=false
    #expect(ChromaKeyRenderer.apply(settings,to:edge) === edge)
}
