import CoreGraphics
import simd

/// Everything the painter needs to know about one instant: where the lights are and what the weather is doing.
/// All of it changes smoothly with time, so two moments a minute apart make almost the same picture.
public struct SkyMoment: Sendable, Equatable {
    /// The real sun and moon, already placed in the window.
    public var sun: Lamp
    public var moon: Lamp
    /// Share of the moon's face that is lit.
    public var moonlit: Float
    /// How far a closed layer of cloud covers the sky behind the hero cloud, 0...1.
    public var cover: Float
    /// Dust and damp in the low air. 1 is a clean day.
    public var haze: Float
    /// Ground fog, 0...1.
    public var fog: Float
    /// Weight of rain or snow under the cloud, 0...1.
    public var fall: Float
    /// How dark the weather is: thick cloud takes light away.
    public var gloom: Float
    /// The one or two clouds on show and how solid each is.
    public var clouds: [Part]

    public struct Part: Sendable, Equatable {
        public var kind: CloudKind
        public var amount: Float
        public init(kind: CloudKind, amount: Float) {
            self.kind = kind
            self.amount = amount
        }
    }

    public init(sun: Lamp, moon: Lamp = Lamp(across: 0, height: -40), moonlit: Float = 0, cover: Float = 0, haze: Float = 1.4,
                fog: Float = 0, fall: Float = 0, gloom: Float = 0, clouds: [Part] = []) {
        self.sun = sun
        self.moon = moon
        self.moonlit = moonlit
        self.cover = cover
        self.haze = haze
        self.fog = fog
        self.fall = fall
        self.gloom = gloom
        self.clouds = clouds
    }
}

/// How the window looks out: which way each part of the screen points.
public enum Outlook {
    /// Height of the horizon as a share of the screen, from the top.
    public static let horizon: Float = 0.780
    /// Degrees of sky for one screen height.
    static let span: Float = 74
    static let sweep: Float = 34 * .pi / 180

    static func view(_ x: Float, _ y: Float) -> SIMD3<Float> {
        direction(across: (x - 0.5) * 2 / reach, height: (horizon - y) * span)
    }

    /// The sun's path is wider than the screen, so its edges are brought in: `across` 1 is just inside the right side.
    static let reach: Float = 0.80

    static func direction(across: Float, height: Float) -> SIMD3<Float> {
        let a = across * reach * sweep, e = height * .pi / 180
        return SIMD3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))
    }

    /// Place on the screen, as shares of its width and height. A light that climbs past 36 degrees is carried out of the
    /// top faster than it really goes, so that it spends little time behind the words.
    public static func place(_ lamp: Lamp) -> SIMD2<Float> {
        SIMD2(0.5 + lamp.across * reach / 2, horizon - (lamp.height + max(lamp.height - 36, 0) * 1.6) / span)
    }

    /// Where the hero cloud hangs in a window of this size, as shares of its width and height.
    /// It is wider than the screen, as a real one would be, and a little below the middle.
    /// `drop` hangs it lower, in shares of the height, where large type needs the space above.
    public static func cloud(in window: CGSize, drop: CGFloat = 0) -> CGRect {
        let wide: CGFloat = 1.20, high = window.width * wide * CGFloat(CloudPlate.high / CloudPlate.wide) / max(window.height, 1)
        return CGRect(x: 0.5 - wide / 2, y: 0.545 + drop - high / 2, width: wide, height: high)
    }
}
