import CoreGraphics

/// Spacing and sizes, on a 4-point step.
enum Metrics {
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    /// Distance from the screen's edge to its content.
    static let margin: CGFloat = 28
    /// The smallest area a finger is asked to hit.
    static let target: CGFloat = 44
    static let barHeight: CGFloat = 60
}
