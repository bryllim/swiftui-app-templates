import SwiftUI

/// The measurements shared by every part of the ring, as shares of its radius.
enum RingShape {
    /// The channel that glows.
    static let channelOuter = 0.862, channelInner = 0.79
    static let landInner = 0.878
    static let dial = 0.777

    /// Room around the ring for its shadow and its glow, as a share of its side. The layers draw into it, and
    /// take no more space on the page for it.
    static let margin = 0.16

    /// The ring's centre and radius inside a canvas that includes the margin.
    static func place(in size: CGSize) -> (center: CGPoint, radius: Double) {
        (CGPoint(x: size.width / 2, y: size.height / 2), min(size.width, size.height) / (1 + 2 * margin) / 2)
    }

    /// The scale runs clockwise from lower left to lower right, like any other gauge.
    static let start = 130.0 * .pi / 180, sweep = 280.0 * .pi / 180

    static func angle(_ share: Double) -> Double { start + sweep * share }

    /// Which share of the scale a point is nearest, or nil if it is not on the ring's side of the middle.
    static func share(at point: CGPoint, in size: CGSize) -> Double? {
        let (x, y) = (point.x - size.width / 2, point.y - size.height / 2)
        guard hypot(x, y) > min(size.width, size.height) * 0.2 else { return nil }
        var angle = atan2(y, x) - start
        while angle < 0 { angle += 2 * .pi }
        // The gap at the bottom belongs to whichever end is closer.
        if angle > sweep { return angle - sweep < (2 * .pi - sweep) / 2 ? 1 : 0 }
        return angle / sweep
    }
}

/// The steel: a rounded bezel, a land for the scale, a black channel, and a shallow turned dial.
/// It only needs drawing again when the light moves.
struct RingSteel: View, Animatable {
    var studio: Studio
    /// The large ring in a session is cropped by the screen and has type where the dial would be.
    var hasDial = true

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(studio.lightX, studio.lightY) }
        set { (studio.lightX, studio.lightY) = (newValue.first, newValue.second) }
    }

    private var bands: [Lathe.Band] {
        let rim: [Lathe.Band] = [
            .init(outer: 1, inner: 0.9965, outerHeight: 0, innerHeight: 0.012),
            .init(outer: 0.9965, inner: 0.99, outerHeight: 0.012, innerHeight: 0.023),
            .init(outer: 0.99, inner: 0.981, outerHeight: 0.023, innerHeight: 0.03),
            .init(outer: 0.981, inner: 0.97, outerHeight: 0.03, innerHeight: 0.033),
            .init(outer: 0.97, inner: RingShape.landInner, outerHeight: 0.033, innerHeight: 0.033, finish: .turned, albedo: studio.isBright ? 0.85 : 0.75),
            .init(outer: RingShape.landInner, inner: 0.872, outerHeight: 0.033, innerHeight: 0.03),
            .init(outer: 0.872, inner: RingShape.channelOuter, outerHeight: 0.03, innerHeight: 0, finish: .satin, albedo: 0.4)
        ]
        let channel = Lathe.Band(outer: RingShape.channelOuter, inner: RingShape.channelInner, outerHeight: 0, innerHeight: 0,
                                 finish: .turned, albedo: 0.1)
        let dial: [Lathe.Band] = [
            .init(outer: RingShape.channelInner, inner: 0.783, outerHeight: 0, innerHeight: 0.016, finish: .satin, albedo: 0.8),
            .init(outer: 0.783, inner: RingShape.dial, outerHeight: 0.016, innerHeight: 0.018, albedo: 0.55),
            .init(outer: RingShape.dial, inner: 0.02, outerHeight: 0.018, innerHeight: 0.0, finish: .turned, albedo: studio.isBright ? 0.95 : 0.13)
        ]
        return rim + [channel] + (hasDial ? dial : Array(dial.prefix(2)))
    }

    var body: some View {
        Canvas { context, size in
            let (center, radius) = RingShape.place(in: size)
            let lathe = Lathe(bands: bands, center: center, radius: radius, studio: studio, samples: 120)
            var steel = context
            if !hasDial {
                // Cut the middle out, so the ground shows through the ring.
                var opening = Path(CGRect(origin: .zero, size: size).insetBy(dx: -40, dy: -40))
                opening.addPath(lathe.disc(RingShape.dial, height: 0))
                steel.clip(to: opening, style: FillStyle(eoFill: true))
            }
            shadow(in: steel, lathe: lathe)
            lathe.drawFace(in: &steel) { index, layer in
                let band = lathe.bands[index]
                switch index {
                case 4: lathe.drawGrooves(in: layer, from: band.inner, to: band.outer, height: 0, strength: studio.isBright ? 0.08 : 0.07)
                case 7: channel(in: layer, lathe: lathe)
                case 10:
                    lathe.drawGrooves(in: layer, from: 0.02, to: band.outer, height: 0, strength: studio.isBright ? 0.045 : 0.035)
                    dialShade(in: layer, lathe: lathe)
                default: break
                }
            }
        }
        .ringMargin()
    }

    /// Blackened, in both schemes: heat needs the dark to be seen.
    private func channel(in context: GraphicsContext, lathe: Lathe) {
        let radius = lathe.radius
        let outer = lathe.disc(RingShape.channelOuter, height: 0)
        context.fill(outer, with: .color(Color(.sRGB, red: 0.03, green: 0.032, blue: 0.036).opacity(studio.isBright ? 0.86 : 0.55)))
        var layer = context
        layer.addFilter(.blur(radius: radius * 0.012))
        var lip = Path(CGRect(x: lathe.center.x - radius * 1.2, y: lathe.center.y - radius * 1.2, width: radius * 2.4, height: radius * 2.4))
        lip.addPath(outer.applying(CGAffineTransform(translationX: -studio.lightX * radius * 0.022, y: -studio.lightY * radius * 0.022)))
        layer.fill(lip, with: .color(.black.opacity(0.85)), style: FillStyle(eoFill: true))
    }

    /// The dial is dished, so it is darker towards its lit edge and falls away in the middle.
    private func dialShade(in context: GraphicsContext, lathe: Lathe) {
        let radius = lathe.radius * RingShape.dial, center = lathe.center
        let toLight = CGPoint(x: center.x + studio.lightX * radius, y: center.y + studio.lightY * radius)
        let depth = studio.isBright ? 0.13 : 0.62
        context.fill(lathe.disc(RingShape.dial, height: 0), with: .linearGradient(
            Gradient(colors: [.black.opacity(depth), .black.opacity(depth * 0.25), .black.opacity(0)]),
            startPoint: toLight, endPoint: CGPoint(x: center.x * 2 - toLight.x, y: center.y * 2 - toLight.y)))
        // Quieter where the figures sit.
        if !studio.isBright {
            context.fill(lathe.disc(RingShape.dial, height: 0), with: .radialGradient(
                Gradient(colors: [.black.opacity(0.62), .black.opacity(0.35), .black.opacity(0)]), center: center, startRadius: 0, endRadius: radius))
        }
    }

    private func shadow(in context: GraphicsContext, lathe: Lathe) {
        guard hasDial else { return }
        var layer = context
        layer.addFilter(.blur(radius: lathe.radius * 0.09))
        layer.fill(lathe.disc(0.95, height: 0).applying(CGAffineTransform(translationX: -studio.lightX * lathe.radius * 0.09, y: lathe.radius * 0.1)),
                   with: .color(.black.opacity(studio.isBright ? 0.24 : 0.7)))
    }
}

/// The scale engraved on the land. Its own layer, so a turning bezel is a rotation and not a redraw.
struct RingScale: View {
    /// Marks in the whole sweep, or all the way round when `isEndless`.
    var count = 100
    var major = 10
    var isEndless = false
    @Environment(\.palette) private var palette

    var body: some View {
        Canvas { context, size in
            let (center, radius) = RingShape.place(in: size)
            let step = (isEndless ? 2 * .pi : RingShape.sweep) / Double(count)
            var fine = Path(), long = Path()
            for index in 0..<(isEndless ? count : count + 1) {
                let angle = RingShape.start + step * Double(index)
                let isMajor = index % major == 0
                let ends = [isMajor ? 0.892 : 0.912, 0.953].map {
                    CGPoint(x: center.x + cos(angle) * $0 * radius, y: center.y + sin(angle) * $0 * radius)
                }
                if isMajor { long.addLines(ends) } else { fine.addLines(ends) }
            }
            let width = max(radius * 0.0052, 0.7)
            let lip = CGAffineTransform(translationX: width * 0.45, y: width * 0.75)
            for (path, scale) in [(fine, 0.85), (long, 1.7)] {
                context.stroke(path.applying(lip), with: .color(.white.opacity(palette.isBright ? 0.8 : 0.2)), lineWidth: width * scale)
                context.stroke(path, with: .color(.black.opacity(palette.isBright ? 0.7 : 0.88)), lineWidth: width * scale)
            }
        }
        .ringMargin()
    }
}

extension View {
    /// Lets a canvas spill past the ring's own frame.
    func ringMargin() -> some View { modifier(RingMargin()) }
}

private struct RingMargin: ViewModifier {
    func body(content: Content) -> some View {
        Color.clear.overlay {
            GeometryReader { proxy in
                let side = min(proxy.size.width, proxy.size.height) * (1 + 2 * RingShape.margin)
                content.frame(width: side, height: side).position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
