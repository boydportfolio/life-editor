/// Static green/blue chroma-key controls shared by preview and export.
/// Tolerance and softness control the matte; spill controls color suppression.
public struct ChromaKeySettings: Codable, Equatable, Sendable {
    public enum KeyColor: String, Codable, CaseIterable, Sendable { case green, blue }
    public var color: KeyColor
    public var tolerance: Double
    public var softness: Double
    public var spill: Double
    public var isEnabled: Bool

    public init(color: KeyColor = .green, tolerance: Double = 0.15,
                softness: Double = 0.1, spill: Double = 0.5, isEnabled: Bool = true) {
        self.color = color; self.tolerance = tolerance; self.softness = softness
        self.spill = spill; self.isEnabled = isEnabled
    }

    public var isValid: Bool {
        [tolerance, softness, spill].allSatisfy { $0.isFinite && (0...1).contains($0) }
    }
}
