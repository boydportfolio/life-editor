/// Bounded Rec. 709 SDR code-value samples for histogram and waveform scopes.
///
/// Waveform arrays are row-major: `level * 128 + column`, with level zero at
/// code value 0 (black) and level 127 at code value 255 (white). These samples
/// describe the supplied opaque RGBA8 values; they are not calibrated or HDR
/// measurements and do not estimate clipping between sampled code values.
public struct VideoScopeSamples: Equatable, Sendable {
    public static let histogramBinCount = 256
    public static let waveformColumns = 128
    public static let waveformLevels = 128
    public static let maximumPixelCount = 512 * 288

    public let red: [Int]
    public let green: [Int]
    public let blue: [Int]
    public let luma: [Int]

    public let redWaveform: [Int]
    public let greenWaveform: [Int]
    public let blueWaveform: [Int]
    public let lumaWaveform: [Int]

    public let sampleCount: Int

    private init(
        red: [Int], green: [Int], blue: [Int], luma: [Int],
        redWaveform: [Int], greenWaveform: [Int], blueWaveform: [Int], lumaWaveform: [Int],
        sampleCount: Int
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luma = luma
        self.redWaveform = redWaveform
        self.greenWaveform = greenWaveform
        self.blueWaveform = blueWaveform
        self.lumaWaveform = lumaWaveform
        self.sampleCount = sampleCount
    }

    /// Analyzes packed, row-major RGBA8 pixels without color-space conversion.
    /// Input must be fully opaque, as expected for the composited viewer image.
    public static func analyze(rgba: [UInt8], width: Int, height: Int) throws -> VideoScopeSamples {
        guard width > 0, height > 0 else { throw VideoScopeSamplesError.invalidDimensions }

        let (pixelCount, pixelOverflow) = width.multipliedReportingOverflow(by: height)
        guard !pixelOverflow, pixelCount <= maximumPixelCount else {
            throw VideoScopeSamplesError.pixelLimitExceeded
        }
        let (byteCount, byteOverflow) = pixelCount.multipliedReportingOverflow(by: 4)
        guard !byteOverflow, rgba.count == byteCount else {
            throw VideoScopeSamplesError.invalidByteCount
        }

        var red = [Int](repeating: 0, count: histogramBinCount)
        var green = [Int](repeating: 0, count: histogramBinCount)
        var blue = [Int](repeating: 0, count: histogramBinCount)
        var luma = [Int](repeating: 0, count: histogramBinCount)
        let waveformCellCount = waveformColumns * waveformLevels
        var redWaveform = [Int](repeating: 0, count: waveformCellCount)
        var greenWaveform = [Int](repeating: 0, count: waveformCellCount)
        var blueWaveform = [Int](repeating: 0, count: waveformCellCount)
        var lumaWaveform = [Int](repeating: 0, count: waveformCellCount)

        for pixel in 0..<pixelCount {
            let offset = pixel * 4
            let r = Int(rgba[offset])
            let g = Int(rgba[offset + 1])
            let b = Int(rgba[offset + 2])
            guard rgba[offset + 3] == 255 else {
                throw VideoScopeSamplesError.nonOpaquePixel(index: pixel)
            }

            // Integer form of round(0.2126R + 0.7152G + 0.0722B).
            let y = (2126 * r + 7152 * g + 722 * b + 5000) / 10000
            red[r] += 1
            green[g] += 1
            blue[b] += 1
            luma[y] += 1

            let x = pixel % width
            let column = width == 1 ? 0 : x * (waveformColumns - 1) / (width - 1)
            let redLevel = r * (waveformLevels - 1) / 255
            let greenLevel = g * (waveformLevels - 1) / 255
            let blueLevel = b * (waveformLevels - 1) / 255
            let lumaLevel = y * (waveformLevels - 1) / 255
            redWaveform[redLevel * waveformColumns + column] += 1
            greenWaveform[greenLevel * waveformColumns + column] += 1
            blueWaveform[blueLevel * waveformColumns + column] += 1
            lumaWaveform[lumaLevel * waveformColumns + column] += 1
        }

        return VideoScopeSamples(
            red: red, green: green, blue: blue, luma: luma,
            redWaveform: redWaveform, greenWaveform: greenWaveform,
            blueWaveform: blueWaveform, lumaWaveform: lumaWaveform,
            sampleCount: pixelCount
        )
    }
}

public enum VideoScopeSamplesError: Error, Equatable, Sendable {
    case invalidDimensions
    case pixelLimitExceeded
    case invalidByteCount
    case nonOpaquePixel(index: Int)
}
