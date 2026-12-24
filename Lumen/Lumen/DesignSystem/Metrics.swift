import CoreGraphics

/// Spacing and sizes, on a 4-point step.
enum Metrics {
    static let hair: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let wide: CGFloat = 40

    /// Distance from the screen's edge to its content.
    static let margin: CGFloat = 24
    /// The smallest area a finger is asked to hit.
    static let target: CGFloat = 44
    static let navHeight: CGFloat = 56
    /// Between one choice and the next on a line of them.
    static let choiceGap: CGFloat = 26
    /// The light at the start of a row.
    static let moon: CGFloat = 38
}
