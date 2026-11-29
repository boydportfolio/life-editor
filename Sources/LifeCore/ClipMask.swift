/// A static shape mask on the project canvas, applied before the clip's visual
/// transform. Geometry is normalized from the top-left corner. Feather is a
/// fraction of the canvas's shorter side; zero keeps a hard antialiased edge.
public struct ClipMask: Codable, Equatable, Sendable {
    public enum Shape: String, Codable, CaseIterable, Sendable { case rectangle, ellipse }
    public var shape: Shape
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var feather: Double
    public var inverted: Bool

    public init(shape: Shape = .rectangle, x: Double = 0.25, y: Double = 0.25,
                width: Double = 0.5, height: Double = 0.5, feather: Double = 0,
                inverted: Bool = false) {
        self.shape = shape; self.x = x; self.y = y
        self.width = width; self.height = height; self.feather = feather
        self.inverted = inverted
    }

    public var isValid: Bool {
        [x, y, width, height, feather].allSatisfy(\.isFinite) &&
        (0...1).contains(x) && (0...1).contains(y) &&
        width > 0 && height > 0 && width <= 1 && height <= 1 &&
        x + width <= 1 && y + height <= 1 && (0...0.5).contains(feather)
    }
}
