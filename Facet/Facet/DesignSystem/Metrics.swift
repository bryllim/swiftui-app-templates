import CoreGraphics

/// Spacing and sizes, on a 4-point step.
enum Metrics {
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let wide: CGFloat = 40

    /// Distance from the screen's edge to its content.
    static let margin: CGFloat = 24
    /// The smallest area a finger is asked to hit.
    static let target: CGFloat = 44
    /// Height of the crown along the bottom, whatever it is being used for.
    static let crown: CGFloat = 60
}
