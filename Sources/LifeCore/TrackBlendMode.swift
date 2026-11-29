/// Compositing applied to a visual track, including both sides of its transitions.
/// A missing value in a legacy project means normal source-over composition.
public enum TrackBlendMode: String, Codable, CaseIterable, Sendable {
    case normal, multiply, screen, overlay, darken, lighten, difference, exclusion, softLight, hardLight

    public var displayName: String {
        switch self {
        case .normal: "Normal"
        case .multiply: "Multiply"
        case .screen: "Screen"
        case .overlay: "Overlay"
        case .darken: "Darken"
        case .lighten: "Lighten"
        case .difference: "Difference"
        case .exclusion: "Exclusion"
        case .softLight: "Soft Light"
        case .hardLight: "Hard Light"
        }
    }
}
