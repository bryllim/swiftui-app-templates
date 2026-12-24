import Foundation

/// Turns a finger going round the stone into minutes. Clockwise adds, and it keeps counting past a
/// full turn, so an hour is two times round.
struct MinuteDial: Hashable, Sendable {
    static let range = 1...90
    static let degreesPerMinute = 12.0

    /// Where the dial has got to, with the fraction the finger is into the next minute.
    private(set) var exact: Double
    private var last: Double?

    init(minutes: Int) {
        exact = Double(Self.clamped(minutes))
    }

    var minutes: Int { Self.clamped(Int(exact.rounded())) }

    /// - Parameter angle: Where the finger is, in degrees clockwise from the top.
    mutating func turn(to angle: Double) {
        defer { last = angle }
        guard let last else { return }
        // The short way round, so crossing the top is a small step and not a whole turn back.
        let step = (angle - last + 540).truncatingRemainder(dividingBy: 360) - 180
        let next = exact + step / Self.degreesPerMinute
        exact = min(max(next, Double(Self.range.lowerBound)), Double(Self.range.upperBound))
    }

    /// The finger has gone. The dial comes to rest on a whole minute.
    mutating func release() {
        last = nil
        exact = Double(minutes)
    }

    static func clamped(_ minutes: Int) -> Int { min(max(minutes, range.lowerBound), range.upperBound) }
}
