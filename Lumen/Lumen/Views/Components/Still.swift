import SwiftUI

/// Draws its content once and shows the picture from then on.
///
/// A disc is a dozen gradients, blurs and masks. Nothing in it changes while it is only
/// being moved, so paging and scrolling move a picture instead of drawing it all again
/// for every frame. Until the picture exists the content itself is shown, so there is
/// never a gap.
struct Still<Content: View>: View {
    /// Everything the content's look depends on, except the palette.
    var key: String
    /// The square the content is drawn in, in points.
    var side: CGFloat
    /// The size to show that square at.
    var shown: CGFloat
    /// Pixels to a point. Soft things need fewer than the screen has.
    var scale: CGFloat
    @ViewBuilder var content: Content

    @Environment(\.palette) private var palette
    /// Bumped when the picture is ready, because the cache itself is not observed.
    @State private var draws = 0

    private var fullKey: String { "\(key)|\(palette.isDark)|\(Int(side.rounded()))|\(scale)" }

    var body: some View {
        Group {
            if let picture = StillCache.picture(fullKey) {
                Image(decorative: picture, scale: scale).resizable().interpolation(.high)
            } else {
                content.frame(width: side, height: side).scaleEffect(side > 0 ? shown / side : 1)
            }
        }
        .frame(width: shown, height: shown)
        .allowsHitTesting(false)
        .task(id: fullKey) {
            guard StillCache.picture(fullKey) == nil else { return }
            StillCache.draw(content.frame(width: side, height: side).environment(\.palette, palette), key: fullKey, scale: scale)
            draws += 1
        }
    }
}

@MainActor
enum StillCache {
    private static let pictures: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 96 * 1_024 * 1_024
        return cache
    }()

    static func picture(_ key: String) -> CGImage? { pictures.object(forKey: key as NSString) }

    static func draw(_ content: some View, key: String, scale: CGFloat) {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        guard let picture = renderer.cgImage else { return }
        pictures.setObject(picture, forKey: key as NSString, cost: picture.bytesPerRow * picture.height)
    }
}

/// A light at rest. Looks exactly like `LightDisc`, and is as cheap to move as a photograph.
struct SettledDisc: View {
    var diameter: CGFloat
    var warmth: Double
    var level: Double
    var filling = LightDisc.Filling.flood
    /// The size to draw it at when `diameter` is still changing.
    var drawnAt: CGFloat?
    /// Turns the lit edge of a dark sphere, in degrees. A disc off to one side catches
    /// its light from the middle of the room.
    var turn: Double = 0

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale

    private var isWhole: Bool { level <= 0 || level >= 1 }

    var body: some View {
        let size = max((drawnAt ?? diameter).rounded(), 1)
        let look = "\(filling.rawValue)|\(Int(warmth * 100))|\(Int((level * 200).rounded()))"
        ZStack {
            if level > 0 || !palette.isDark {
                Still(key: "surround|\(look)", side: size * DiscSurround.spread, shown: diameter * DiscSurround.spread,
                      scale: size > 120 ? 1 : 2) {
                    DiscSurround(diameter: size, warmth: warmth, level: level, filling: filling)
                }
            }
            Still(key: "face|\(look)", side: size * DiscFace.spread, shown: diameter * DiscFace.spread, scale: displayScale) {
                DiscFace(diameter: size, warmth: warmth, level: level, filling: filling)
            }
            // A part-lit moon would read as a different amount if it were turned, and in a
            // pale room the light always comes from above.
            .rotationEffect(.degrees(palette.isDark && isWhole ? turn : 0))
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }
}

/// The corona as a picture: nine hundred rays are too many to draw while anything moves.
struct SettledCorona: View {
    var warmth: Double
    var diameter: CGFloat
    var strength: Double
    var drawnAt: CGFloat?

    @Environment(\.palette) private var palette

    var body: some View {
        let size = max((drawnAt ?? diameter).rounded(), 1)
        Still(key: "corona|\(Int(warmth * 100))|\(Int(strength * 100))", side: size * 3, shown: diameter * 3, scale: size > 120 ? 1.5 : 3) {
            Corona(temperature: palette.temperature(warmth), diameter: size, strength: strength)
        }
        .frame(width: diameter, height: diameter)
    }
}
