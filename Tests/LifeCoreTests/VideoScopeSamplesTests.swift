import Testing
import LifeCore

@Test func videoScopeSamplesSolidColorsUseEncodedRec709Values() throws {
    let black = try VideoScopeSamples.analyze(rgba: [0, 0, 0, 255], width: 1, height: 1)
    #expect(black.sampleCount == 1)
    #expect(black.red[0] == 1 && black.green[0] == 1 && black.blue[0] == 1 && black.luma[0] == 1)
    #expect(black.lumaWaveform[0] == 1)

    let red = try VideoScopeSamples.analyze(rgba: [255, 0, 0, 255], width: 1, height: 1)
    #expect(red.red[255] == 1 && red.green[0] == 1 && red.blue[0] == 1)
    #expect(red.luma[54] == 1)
    #expect(red.redWaveform[127 * 128] == 1)
    #expect(red.lumaWaveform[(26 * 128)] == 1)

    let white = try VideoScopeSamples.analyze(rgba: [255, 255, 255, 255], width: 1, height: 1)
    #expect(white.red[255] == 1 && white.green[255] == 1 && white.blue[255] == 1 && white.luma[255] == 1)
    #expect(white.lumaWaveform[127 * 128] == 1)
}

@Test func videoScopeSamplesGradientSpansWaveformColumnsAndLevels() throws {
    let samples = try VideoScopeSamples.analyze(
        rgba: [0, 0, 0, 255, 255, 255, 255, 255], width: 2, height: 1
    )
    #expect(samples.sampleCount == 2)
    #expect(samples.lumaWaveform[0 * 128 + 0] == 1)
    #expect(samples.lumaWaveform[127 * 128 + 127] == 1)
    #expect(samples.redWaveform[0 * 128 + 0] == 1)
    #expect(samples.redWaveform[127 * 128 + 127] == 1)
    #expect(samples.lumaWaveform.reduce(0, +) == samples.sampleCount)
}

@Test func videoScopeSamplesRejectsInvalidBoundsByteCountsAndTransparency() {
    #expect(throws: VideoScopeSamplesError.self) {
        try VideoScopeSamples.analyze(rgba: [], width: 0, height: 1)
    }
    #expect(throws: VideoScopeSamplesError.self) {
        try VideoScopeSamples.analyze(rgba: [], width: Int.max, height: 2)
    }
    #expect(throws: VideoScopeSamplesError.self) {
        try VideoScopeSamples.analyze(rgba: [], width: 513, height: 288)
    }
    #expect(throws: VideoScopeSamplesError.self) {
        try VideoScopeSamples.analyze(rgba: [0, 0, 0], width: 1, height: 1)
    }
    #expect(throws: VideoScopeSamplesError.nonOpaquePixel(index: 0)) {
        try VideoScopeSamples.analyze(rgba: [0, 0, 0, 254], width: 1, height: 1)
    }
}
