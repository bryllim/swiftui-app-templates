import Foundation

/// What a record is made of, and what is cut into it.
public struct Pressing: Sendable, Hashable {
    /// The colour white light has left after passing once through the resin.
    public var tint: Colour
    /// The second colour of a marbled or two-colour record.
    public var second: Colour?
    public var pattern: Pattern
    /// How much light the resin holds and gives back, 0 to 1. Clear resin holds very little.
    public var body: Float
    /// Where on the pressing machine the pigment happened to flow.
    public var seed: UInt32
    public var cut: Cut

    public enum Pattern: Sendable, Hashable { case plain, marbled, halves }

    public init(tint: Colour, second: Colour? = nil, pattern: Pattern = .plain, body: Float = 1, seed: UInt32 = 1, cut: Cut = Cut()) {
        (self.tint, self.second, self.pattern, self.body) = (tint, second, pattern, body)
        (self.seed, self.cut) = (seed, cut)
    }
}

/// One side of a record as distances from the spindle, with the rim at 1.
public struct Cut: Sendable, Hashable {
    /// Each track, outermost first.
    public var bands: [Band]

    public struct Band: Sendable, Hashable {
        public var outer: Float
        public var inner: Float
        /// How loud the track is along its length, 0 to 1. Loud grooves swing wider and catch more light.
        public var loudness: [Float]

        public init(outer: Float, inner: Float, loudness: [Float] = []) {
            (self.outer, self.inner, self.loudness) = (outer, inner, loudness)
        }
    }

    public init(bands: [Band] = [Band(outer: 0.955, inner: 0.45)]) { self.bands = bands }
}

/// Fixed proportions of a twelve-inch record.
public enum Disc {
    public static let label: Float = 0.334
    public static let hole: Float = 0.024
    public static let leadIn: Float = 0.955
}
