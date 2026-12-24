import SwiftUI

/// The heat in the channel, and the light it throws on the steel around it.
struct RingHeat: View, Animatable {
    struct Arc: Equatable, Sendable {
        var from: Double, to: Double
        /// 1 glows in full, 0 has been left to go dull so that another can be read.
        var emphasis = 1.0
    }

    /// Arcs on the scale, each from 0 to 1, in order.
    var arcs: [Arc]
    /// How much of the reading has been reached. Animate this from 0 and the gauge rises.
    var level: Double
    /// The temperature at the tip, and at the start of the scale.
    var tip: Double
    var root = 0.3
    var hasPointer = true
    /// All the way round from the top, instead of along the scale.
    var isFull = false
    /// Left to cool, it fades into the steel as it goes. A gauge at a low reading stays an ember you can read.
    var isCooling = false
    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(level, AnimatablePair(tip, root)) }
        set { (level, tip, root) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    private var end: Double { (arcs.last?.to ?? 0) * level }

    private func angle(_ share: Double) -> Double { isFull ? -.pi / 2 + 2 * .pi * share : RingShape.angle(share) }

    var body: some View {
        Canvas { context, size in
            let (center, radius) = RingShape.place(in: size)
            guard end > 0.0005 else {
                if hasPointer { pointer(in: context, center: center, radius: radius) }
                return
            }
            for arc in arcs { draw(arc, in: context, center: center, radius: radius) }
            if hasPointer { pointer(in: context, center: center, radius: radius) }
        }
        .ringMargin()
    }

    private func draw(_ arc: Arc, in context: GraphicsContext, center: CGPoint, radius: Double) {
        let middle = (RingShape.channelOuter + RingShape.channelInner) / 2 * radius
        let channel = (RingShape.channelOuter - RingShape.channelInner) * radius
        // A hair of dark between neighbours, the same length whatever the size of the ring.
        let gap = arc.from > 0 ? channel * 0.2 / middle / (isFull ? 2 * .pi : RingShape.sweep) : 0
        let from = arc.from * level + gap, to = arc.to * level
        guard to > from else { return }
        var line = Path()
        line.addArc(center: center, radius: middle, startAngle: .radians(angle(from)), endAngle: .radians(angle(to)), clockwise: false)

        // Metal stops giving off light well before it is cold.
        let glow = isCooling ? min(max((tip - 0.08) / 0.5, 0), 1) : 1
        func stroke(_ context: GraphicsContext, width: Double, lift: Double, opacity: Double, floor: Double = 0) {
            context.stroke(line, with: gradient(center: center, lift: lift * glow, emphasis: arc.emphasis, opacity: opacity * min(glow * 1.6, 1), floor: floor),
                           style: StrokeStyle(lineWidth: width, lineCap: .butt))
        }
        if palette.isBright {
            // Orange light on pale metal is the metal multiplied by orange. Added on top it would only look like paint.
            // A dull red would leave a stain, so what falls on the metal is never cooler than orange, only fainter.
            for (width, blur, opacity) in [(3.4, 1.1, 0.42), (1.8, 0.75, 0.42)] {
                var warmth = context
                warmth.clip(to: Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)))
                warmth.blendMode = .multiply
                warmth.addFilter(.blur(radius: channel * blur))
                stroke(warmth, width: channel * width, lift: 0, opacity: opacity * arc.emphasis * glow, floor: 0.66)
            }
        }
        // Light in the air and on the steel, widest first.
        var spill = context
        spill.blendMode = palette.isBright ? .normal : .plusLighter
        spill.addFilter(.blur(radius: channel * 1.5))
        stroke(spill, width: channel * 1.7, lift: -0.06, opacity: (palette.isBright ? 0.1 : 0.24) * arc.emphasis * glow)
        var halo = context
        halo.blendMode = palette.isBright ? .normal : .plusLighter
        halo.addFilter(.blur(radius: channel * 0.42))
        stroke(halo, width: channel * 1.1, lift: -0.04, opacity: (palette.isBright ? 0.3 : 0.5) * arc.emphasis * glow)
        // The filament: cooler at its edges, hottest along the middle.
        stroke(context, width: channel * 0.86, lift: palette.isBright ? -0.34 : -0.16, opacity: 1)
        var middleLayer = context
        middleLayer.addFilter(.blur(radius: channel * 0.12))
        stroke(middleLayer, width: channel * 0.46, lift: palette.isBright ? -0.1 : 0.04, opacity: 0.95)
        stroke(middleLayer, width: channel * 0.16, lift: palette.isBright ? 0.1 : 0.2, opacity: 0.85)
    }

    private func gradient(center: CGPoint, lift: Double, emphasis: Double, opacity: Double, floor: Double = 0) -> GraphicsContext.Shading {
        let turn = isFull ? 1 : RingShape.sweep / (2 * .pi)
        let stops: [Gradient.Stop] = (0...24).map { step in
            let share = Double(step) / 24
            let near = end > 0 ? min(share / end, 1) : 0
            let temperature = isFull ? tip : root + (tip - root) * pow(near, 1.7)
            let value = max(temperature + lift, 0.03) * (0.42 + 0.58 * emphasis)
            let shown = floor > 0 ? opacity * min(value / floor, 1) : opacity
            return .init(color: Heat.color(max(value, floor)).opacity(shown), location: share * turn)
        }
        // Holds the last colour through the gap, so the seam never shows.
        return .conicGradient(Gradient(stops: stops + [.init(color: stops[24].color, location: 1)]), center: center,
                              angle: .radians(angle(0)), options: [])
    }

    /// A machined blade across the channel, casting a short shadow.
    private func pointer(in context: GraphicsContext, center: CGPoint, radius: Double) {
        let spot = angle(end)
        func blade(_ inner: Double, _ outer: Double, width: Double) -> Path {
            var path = Path(roundedRect: CGRect(x: inner * radius, y: -width / 2, width: (outer - inner) * radius, height: width),
                            cornerRadius: width / 2)
            path = path.applying(CGAffineTransform(translationX: center.x, y: center.y).rotated(by: spot))
            return path
        }
        let width = max(radius * 0.016, 2.4)
        var layer = context
        layer.addFilter(.blur(radius: width * 0.8))
        layer.fill(blade(0.755, 0.915, width: width * 1.5).applying(CGAffineTransform(translationX: width * 0.4, y: width * 0.8)),
                   with: .color(.black.opacity(0.75)))
        context.fill(blade(0.755, 0.915, width: width), with: .color(.white))
        context.stroke(blade(0.755, 0.915, width: width), with: .color(.black.opacity(0.35)), lineWidth: 0.5)
    }
}

/// A strike at the top of the ring. It runs down both sides at once, white at the front and red behind, and is gone
/// where the two meet.
struct RingStrike: View, Animatable {
    /// Counts strikes. Dark at every whole number, and part of the way round in between.
    var struck: Double
    @Environment(\.palette) private var palette

    nonisolated var animatableData: Double {
        get { struck }
        set { struck = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let progress = struck - struck.rounded(.down)
            guard progress > 0 else { return }
            let (center, radius) = RingShape.place(in: size)
            let middle = (RingShape.channelOuter + RingShape.channelInner) / 2 * radius
            let channel = (RingShape.channelOuter - RingShape.channelInner) * radius
            let power = min(progress / 0.05, 1) * pow(1 - progress, 0.7)
            let ring = Path(ellipseIn: CGRect(x: center.x - middle, y: center.y - middle, width: middle * 2, height: middle * 2))
            func flash(hottest: Double, strength: Double) -> GraphicsContext.Shading {
                .conicGradient(Gradient(stops: Self.stops(front: progress, hottest: hottest, strength: strength * power)), center: center,
                               angle: .radians(-.pi / 2), options: [])
            }
            // Added to the heat already in the channel, never painted over it: behind the front it must not get darker.
            var light = context
            if !palette.isBright { light.blendMode = .plusLighter }
            light.stroke(ring, with: flash(hottest: 1, strength: 1), lineWidth: channel * 0.9)
            light.addFilter(.blur(radius: channel * 0.8))
            light.stroke(ring, with: flash(hottest: 0.75, strength: 0.75), lineWidth: channel * 2.6)
        }
        .ringMargin()
    }

    /// One turn of the ring from the top: a front on each side with its tail behind it, each step of it cooler.
    nonisolated private static func stops(front: Double, hottest: Double, strength: Double) -> [Gradient.Stop] {
        let steps = 14, tail = 0.32, edge = front / 2
        let side: [Gradient.Stop] = (0...steps).map { step in
            let share = 1 - Double(step) / Double(steps)
            let color = Heat.color(hottest - (hottest - 0.45) * share).opacity(pow(1 - share, 2) * strength)
            return .init(color: color, location: max(edge - tail / 2 * share, 0))
        } + [.init(color: Heat.color(hottest).opacity(0), location: min(edge + 0.004, 0.5))]
        return side + side.reversed().map { .init(color: $0.color, location: 1 - $0.location) }
    }
}
