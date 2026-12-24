import SwiftUI

/// A goal as a pearl still growing. The hairline round it is the size it will be when the goal is
/// reached; every deposit has left a layer, and one still being typed shows as light around it.
struct GrowingPearl: View, Animatable {
    /// 0 to 1.
    var progress: Double
    /// Where it would be once the amount being typed is in.
    var next: Double
    /// Where it stood after each deposit so far.
    var layers: [Double] = []
    var light: PearlLight = PearlMood.bright.light
    @Environment(\.colorScheme) private var scheme

    init(progress: Double, next: Double? = nil, layers: [Double] = [], light: PearlLight? = nil) {
        self.progress = progress
        self.next = next ?? progress
        self.layers = layers
        self.light = light ?? (progress >= 1 ? PearlMood.whole : .bright).light
    }

    nonisolated var animatableData: AnimatablePair<PearlLight.Vector, AnimatablePair<Double, Double>> {
        get { AnimatablePair(light.animatableData, AnimatablePair(progress, next)) }
        set {
            light.animatableData = newValue.first
            progress = newValue.second.first
            next = newValue.second.second
        }
    }

    /// Money covers area, so half the money looks like half the pearl.
    private static func share(_ progress: Double) -> CGFloat { max(min(max(progress, 0), 1).squareRoot(), 0.1) }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let now = side * Self.share(progress)
            let then = side * Self.share(next)
            ZStack {
                Circle().strokeBorder(Palette.hairline, lineWidth: 1)
                if then > now { nextLayer(then) }
                // Money coming out leaves the outline of what was there.
                PearlSphere(light: light, isResting: false).frame(width: min(now, then), height: min(now, then))
                rings(side: side, within: min(now, then))
                if then < now { Circle().strokeBorder(Palette.inkFaint, lineWidth: 1).frame(width: now, height: now) }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    /// The layer about to be added: clear nacre, brightest at its own edge.
    private func nextLayer(_ width: CGFloat) -> some View {
        let isDark = scheme == .dark
        let sweep = AngularGradient(
            colors: [Palette.rose, Palette.ink.faded(isDark ? 1 : 0.4), Palette.blue, Palette.green, Palette.rose].map { $0.color(scheme) },
            center: .center, angle: .degrees(-150)
        )
        return ZStack {
            Circle().fill(sweep).opacity(isDark ? 0.2 : 0.3)
            Circle().strokeBorder(sweep, lineWidth: 1.5).opacity(0.9)
            Circle().strokeBorder(sweep, lineWidth: 5).blur(radius: 5).opacity(isDark ? 0.6 : 0.5)
        }
        .frame(width: width, height: width)
    }

    /// Where each layer ended, as a line so fine it is only seen when looked for.
    private func rings(side: CGFloat, within limit: CGFloat) -> some View {
        ZStack {
            ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                let width = side * Self.share(layer)
                if width < limit - 3 {
                    Circle()
                        .strokeBorder(
                            LinearGradient(colors: [.black.opacity(0.18), .white.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 0.75
                        )
                        .frame(width: width, height: width)
                }
            }
        }
    }
}

extension Goal {
    /// How far along it was after each deposit, for the layers of its pearl.
    var layers: [Double] {
        var total = Money.zero
        return movements.map { movement in
            total += movement.amount
            return min(max(total.fraction(of: target), 0), 1)
        }
    }
}

#Preview("Growing") {
    HStack(spacing: 24) {
        GrowingPearl(progress: 0)
        GrowingPearl(progress: 0.4, next: 0.6, layers: [0.1, 0.25, 0.4])
        GrowingPearl(progress: 1)
    }
    .padding(24)
    .background(Palette.ground)
}
