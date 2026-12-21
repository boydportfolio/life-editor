import Foundation

/// Streaming 48 kHz mono detector using the four-phase, 12-tap interpolator in
/// ITU-R BS.1770-5 Annex 2 (192 kHz oversampling). Peak includes original samples
/// and the zero-padded filter tail. This is an estimate, not codec overshoot prediction.
/// https://www.itu.int/rec/R-REC-BS.1770-5-202311-I
struct TruePeakDetector {
    private static let rows: [[Double]] = [
        [0.001708984375,-0.0291748046875,-0.0189208984375,-0.00830078125],
        [0.010986328125,0.029296875,0.0330810546875,0.014892578125],
        [-0.0196533203125,-0.0517578125,-0.0582275390625,-0.026611328125],
        [0.033203125,0.089111328125,0.1015625,0.047607421875],
        [-0.0594482421875,-0.16650390625,-0.2003173828125,-0.102294921875],
        [0.1373291015625,0.465087890625,0.77978515625,0.97216796875],
        [0.97216796875,0.77978515625,0.465087890625,0.1373291015625],
        [-0.102294921875,-0.2003173828125,-0.16650390625,-0.0594482421875],
        [0.047607421875,0.1015625,0.089111328125,0.033203125],
        [-0.026611328125,-0.0582275390625,-0.0517578125,-0.0196533203125],
        [0.014892578125,0.0330810546875,0.029296875,0.010986328125],
        [-0.00830078125,-0.0189208984375,-0.0291748046875,0.001708984375]
    ]
    private static let phases = (0..<4).map { phase in rows.map { $0[phase] } }
    private var history = [Double](repeating: 0, count: 24)
    private var cursor = 0
    private(set) var peak = 0.0
    mutating func sample(_ value: Double) {
        cursor = (cursor + 11) % 12
        history[cursor] = value; history[cursor + 12] = value
        peak = max(peak, abs(value))
        for phase in Self.phases {
            var interpolated = 0.0
            for tap in 0..<12 { interpolated += history[cursor + tap] * phase[tap] }
            peak = max(peak, abs(interpolated))
        }
    }
    var finishedPeak: Double {
        var result = self
        for _ in 0..<12 { result.sample(0) }
        return result.peak
    }
}
