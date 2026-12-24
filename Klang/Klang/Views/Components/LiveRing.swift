import SwiftUI

/// The ring in a session. While you lift it is far larger than the screen, an arc of it across the top, and its
/// channel heats with the effort on the wheels. Log a set and it is struck: a flash runs down both sides while the
/// ring draws in under the point where it was hit, and then it cools for as long as you rest.
struct LiveRing: View {
    /// Effort of the set on the wheels, from 0 to 1.
    let effort: Double
    let rest: RestTimer?
    /// Position of the weight wheel in steps. The bezel turns with it.
    let position: Int
    /// Goes up with every set logged.
    let strikes: Int
    let size: CGSize
    let top: CGFloat
    /// Strikes that have run their course. It chases `strikes`, and what lies between two whole numbers is a flash on
    /// its way round, so a second strike during the first still shows.
    @State private var struck = 0.0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    nonisolated static func large(in width: CGFloat) -> CGFloat { width * 1.62 }
    nonisolated static func small(in size: CGSize) -> CGFloat { min(size.width - 30, size.height * 0.5) }

    var body: some View {
        let large = Self.large(in: size.width), small = Self.small(in: size)
        ZStack {
            RingSteel(studio: studio, hasDial: false)
            RingScale(count: 180, major: 10, isEndless: true)
                .rotationEffect(.degrees(Double(position) * -2))
                .animation(motion.settle, value: position)
            if let rest {
                TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
                    let left = rest.fractionLeft(at: timeline.date)
                    RingHeat(arcs: [.init(from: 0, to: max(left, 0.001))], level: 1, tip: Self.temperature(left), isFull: true,
                             isCooling: true)
                }
                .transition(.opacity)
                .zIndex(1)
            } else {
                RingHeat(arcs: [.init(from: 0, to: reading)], level: 1, tip: 0.28 + 0.68 * effort, root: 0.05)
                    .animation(motion.settle, value: effort)
                    .transition(.opacity)
                    // Without it, heat on its way out drops behind the steel and the arc goes dark at once.
                    .zIndex(1)
            }
            RingStrike(struck: struck).zIndex(2)
        }
        .frame(width: large, height: large)
        .mask { Self.falloff(isWhole: rest != nil, side: large) }
        // Held at the top, so the big arc and the small ring are plainly the same piece of steel.
        .scaleEffect(rest == nil ? 1 : small / large, anchor: .top)
        .position(x: size.width / 2, y: top + large / 2)
        .animation(motion.move, value: rest == nil)
        .onChange(of: strikes) {
            withAnimation(motion.isReduced ? nil : .timingCurve(0.3, 0.1, 0.55, 1, duration: 1.15)) { struck = Double(strikes) }
        }
        .onAppear { struck = Double(strikes) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Struck steel starts almost white, spends the middle of the rest going from orange to a dull red, and is bare
    /// metal again when it is time to lift.
    nonisolated static func temperature(_ left: Double) -> Double { 0.98 * pow(left, 0.72) }

    /// While lifting, the light only reaches the top of the ring: the rest is in the dark, out of the way.
    static func falloff(isWhole: Bool, side: CGFloat) -> some View {
        ZStack {
            LinearGradient(stops: [.init(color: .black, location: 0.36), .init(color: .clear, location: 0.62)],
                           startPoint: .top, endPoint: .bottom)
            Rectangle().opacity(isWhole ? 1 : 0)
        }
        .padding(-side * RingShape.margin)
    }

    private var studio: Studio {
        var studio = palette.studio
        if !studio.isBright { studio.power = 1.15 }
        return studio
    }

    /// Only the top of the ring is on screen, so the whole range of effort has to fit in that part of the scale.
    private var reading: Double { 0.38 + 0.225 * effort }
}
