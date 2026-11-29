import CoreImage
import LifeCore

/// The same linear-working-space blend graph is used for playback and export.
/// Modes belong to a track, so a transition pair is blended once at that track's
/// layer position after its two clip images have been combined.
enum TrackBlendRenderer {
    static func composite(_ foreground: CIImage, over background: CIImage, mode: TrackBlendMode?) -> CIImage {
        let filter: String
        switch mode ?? .normal {
        case .normal:
            return foreground.composited(over: background).cropped(to: background.extent)
        case .multiply: filter = "CIMultiplyBlendMode"
        case .screen: filter = "CIScreenBlendMode"
        case .overlay: filter = "CIOverlayBlendMode"
        case .darken: filter = "CIDarkenBlendMode"
        case .lighten: filter = "CILightenBlendMode"
        case .difference: filter = "CIDifferenceBlendMode"
        case .exclusion: filter = "CIExclusionBlendMode"
        case .softLight: filter = "CISoftLightBlendMode"
        case .hardLight: filter = "CIHardLightBlendMode"
        }
        return foreground.applyingFilter(filter, parameters: [kCIInputBackgroundImageKey: background])
            .cropped(to: background.extent)
    }
}
