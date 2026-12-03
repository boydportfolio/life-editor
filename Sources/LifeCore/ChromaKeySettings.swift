import Foundation

/// Static chroma-key controls shared by preview and export. Custom samples are
/// opaque sRGB colors; the renderer converts them to its linear working space.
public struct ChromaKeySettings: Codable, Equatable, Sendable {
    public enum KeyColor: String, Codable, CaseIterable, Sendable { case green, blue, custom }
    public var color: KeyColor
    public var tolerance: Double
    public var softness: Double
    public var spill: Double
    public var isEnabled: Bool
    public var customColor: RGBAColor?

    public init(color: KeyColor = .green, tolerance: Double = 0.15,
                softness: Double = 0.1, spill: Double = 0.5, isEnabled: Bool = true,
                customColor: RGBAColor? = nil) {
        self.color = color; self.tolerance = tolerance; self.softness = softness
        self.spill = spill; self.isEnabled = isEnabled; self.customColor = customColor
    }

    /// Near-neutral samples do not define a useful chromatic direction. Reject
    /// them explicitly instead of exposing an enabled control with no effect.
    public static func acceptsCustomColor(_ sample: RGBAColor) -> Bool {
        guard sample.isValid, sample.alpha == 1 else { return false }
        let rgb = [sample.red, sample.green, sample.blue].map(WhiteBalance.linear)
        return rgb.max()! - rgb.min()! >= 0.02
    }

    public var isValid: Bool {
        [tolerance, softness, spill].allSatisfy { $0.isFinite && (0...1).contains($0) } &&
        (customColor.map(Self.acceptsCustomColor) ?? (color != .custom))
    }
}
