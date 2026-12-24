import CoreGraphics
import Foundation

/// Everything a picture of sand depends on. Two equal scenes make the same picture.
public struct SandScene: Hashable, Sendable {
    /// A stone lying in the sand with rings raked round it.
    public struct Plot: Hashable, Sendable {
        public var centre: CGPoint
        public var outline: Outline
        public var rings: Int
        /// From one groove to the next, in points.
        public var spacing: CGFloat
        /// Whether a stone lies here to throw a shadow.
        public var hasStone: Bool
        /// Whether the last ridge breaks up into the sand around it. Left off where a mask decides which
        /// ridge is the last.
        public var isFrayed: Bool

        public init(centre: CGPoint, outline: Outline, rings: Int, spacing: CGFloat, hasStone: Bool = true, isFrayed: Bool = true) {
            self.centre = centre
            self.outline = outline
            self.rings = rings
            self.spacing = spacing
            self.hasStone = hasStone
            self.isFrayed = isFrayed
        }

        /// Bare sand between the stone and the first groove.
        public static let margin: CGFloat = 5
    }

    /// Lines raked across the whole width. They run close together over quiet ground and spread apart
    /// where `heights` are greater, so their top edge is a curve that can be read.
    public struct Furrows: Hashable, Sendable {
        /// Where the lowest line runs, in points from the top.
        public var base: CGFloat
        /// How far the lines reach above `base`, evenly spaced from `left` to `right`. Past either end they
        /// carry on level.
        public var heights: [CGFloat]
        public var left: CGFloat
        public var right: CGFloat
        public var lines: Int

        public init(base: CGFloat, heights: [CGFloat], left: CGFloat, right: CGFloat, lines: Int) {
            self.base = base
            self.heights = heights
            self.left = left
            self.right = right
            self.lines = lines
        }

        /// How far the lines reach at a place across the picture. One smooth curve runs through every height
        /// without ever going past the ones on either side of it, so a hill never looks higher than it is.
        public func height(at x: CGFloat) -> CGFloat {
            guard let first = heights.first, let last = heights.last, heights.count > 1, right > left else { return heights.first ?? 0 }
            let place = (x - left) / (right - left) * CGFloat(heights.count - 1)
            if place <= 0 { return first }
            if place >= CGFloat(heights.count - 1) { return last }
            let index = Int(place), t = place - CGFloat(index), rest = 1 - t
            let from = heights[index], to = heights[index + 1]
            return from * (1 + 2 * t) * rest * rest + slope(index) * t * rest * rest + to * t * t * (3 - 2 * t) - slope(index + 1) * t * t * rest
        }

        /// How steeply the curve passes through one height: level at a top or in a hollow, and at both ends.
        private func slope(_ index: Int) -> CGFloat {
            guard index > 0, index < heights.count - 1 else { return 0 }
            let before = heights[index] - heights[index - 1], after = heights[index + 1] - heights[index]
            guard before * after > 0 else { return 0 }
            return 2 * before * after / (before + after)
        }
    }

    /// The one light in the scene.
    public struct Light: Hashable, Sendable {
        /// Which side it comes from, in degrees clockwise from the top of the screen.
        public var bearing: Double
        /// How high it stands, in degrees. The lower, the longer every shadow.
        public var height: Double
        public var strength: Double
        /// 0 is the ordinary light. 1 is moonlight, with blue in it.
        public var cold: Double

        public init(bearing: Double, height: Double, strength: Double, cold: Double = 0) {
            self.bearing = bearing
            self.height = height
            self.strength = strength
            self.cold = cold
        }
    }

    public enum Surface: Hashable, Sendable {
        case smooth
        /// Long low waves, as wind or water leaves them.
        case rippled
    }

    public var size: CGSize
    public var scale: CGFloat
    public var isDark: Bool
    public var plots: [Plot]
    public var furrows: Furrows?
    public var surface: Surface
    public var light: Light
    /// Where the light falls strongest, as a share of the size, and how far it reaches in points.
    public var pool: CGPoint
    public var reach: CGFloat
    /// Shifts the grain, for sand that carries on from one picture to the next.
    public var origin: CGPoint
    /// Lit alike from top to bottom, for sand that scrolls.
    public var isEven: Bool

    public init(size: CGSize, scale: CGFloat, isDark: Bool, plots: [Plot] = [], furrows: Furrows? = nil, surface: Surface = .smooth, light: Light,
                pool: CGPoint = CGPoint(x: 0.42, y: 0.32), reach: CGFloat = 520, origin: CGPoint = .zero, isEven: Bool = false) {
        self.size = size
        self.scale = scale
        self.isDark = isDark
        self.plots = plots
        self.furrows = furrows
        self.surface = surface
        self.light = light
        self.pool = pool
        self.reach = reach
        self.origin = origin
        self.isEven = isEven
    }
}
