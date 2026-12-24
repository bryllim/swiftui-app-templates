import SwiftUI

/// The month's limits as one thin ring, a segment to a category. The light stands still above it and
/// the ring turns, so whatever is chosen is whatever has come round into the light.
struct BudgetDial: View {
    let categories: [CategoryStatus]
    let money: MoneyFormat
    @Binding var selection: UUID?
    let open: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far the ring has been turned, in radians. Never wrapped, so it always takes the short way.
    @State private var turn: Double?
    /// Where the turn stood when the finger went down.
    @State private var held: Double?
    @State private var drawn: CGFloat = 0
    @State private var side: CGFloat = 320

    private var ring: DialRing { DialRing(categories: categories) }
    private var chosen: CategoryStatus? { categories.first { $0.id == selection } ?? categories.first }

    var body: some View {
        let ring = ring
        let rest = ring.turn(bringing: chosen?.id, from: 0)
        ZStack {
            DialDrawing(ring: ring, turn: turn ?? rest, drawn: drawn)
                .contentShape(Circle().inset(by: -14))
                .gesture(SpatialTapGesture().onEnded { tap($0.location, ring: ring, rest: rest) })
            if let chosen { reading(chosen) }
        }
        .aspectRatio(1, contentMode: .fit)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { side = $0 }
        .onSidewaysDrag { drag in
            let start = held ?? turn ?? rest
            held = start
            let now = start + Double(drag.distance / (side / 2))
            turn = now
            if let id = ring.category(under: now), id != selection { select(id) }
        } ended: { drag in
            let landing = (held ?? turn ?? rest) + Double(drag.predictedDistance / (side / 2))
            held = nil
            bring(ring.category(under: landing) ?? selection, near: landing, ring: ring)
        }
        .onChange(of: selection) { _, id in if held == nil { bring(id, near: turn ?? rest, ring: ring) } }
        .onAppear { withAnimation(Motion.draw.animation(reduced: reduceMotion)) { drawn = 1 } }
        .sensoryFeedback(Haptic.tick, trigger: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Category limits")
        .accessibilityValue(chosen.map(spoken) ?? "")
        .accessibilityHint("Swipe up or down to change category")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if let chosen { open(chosen.id) } }
        .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }
    }

    // MARK: Inside

    private func reading(_ status: CategoryStatus) -> some View {
        Button { open(status.id) } label: {
            VStack(spacing: 0) {
                Icon(symbol: status.category.symbol, size: 28)
                    .padding(.bottom, 22)
                FigureText(money: status.left.magnitude, format: money, width: side * 0.66, size: 60, isOver: status.isOver)
                Text(status.isOver ? "over in \(status.category.name)" : "left in \(status.category.name)")
                    .typeStyle(.body, maximumScale: 1.6)
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .contentTransition(.opacity)
                    .padding(.top, 16)
            }
            .frame(width: side * 0.72)
            .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .motion(.count, value: status)
    }

    private func spoken(_ status: CategoryStatus) -> String {
        "\(status.category.name). \(money.string(status.left.magnitude)) \(status.isOver ? "over" : "left") of \(money.string(status.limit))"
    }

    // MARK: Turning

    private func select(_ id: UUID) {
        withAnimation(Motion.count.animation(reduced: reduceMotion)) { selection = id }
    }

    private func bring(_ id: UUID?, near place: Double, ring: DialRing) {
        if let id, id != selection { select(id) }
        withAnimation(Motion.surface.animation(reduced: reduceMotion)) { turn = ring.turn(bringing: id, from: place) }
    }

    private func step(_ count: Int) {
        guard let index = categories.firstIndex(where: { $0.id == chosen?.id }) else { return }
        select(categories[(index + count + categories.count) % categories.count].id)
    }

    private func tap(_ point: CGPoint, ring: DialRing, rest: Double) {
        let angle = atan2(point.y - side / 2, point.x - side / 2) + .pi / 2
        bring(ring.category(under: (turn ?? rest) - angle), near: turn ?? rest, ring: ring)
    }
}

/// Where each category sits on the ring, in radians clockwise from the first one's start.
struct DialRing: Equatable {
    struct Segment: Equatable, Identifiable {
        let id: UUID
        let start: Double
        let end: Double
        /// The share of the limit still there.
        let left: Double
        let isOver: Bool
        var middle: Double { (start + end) / 2 }
    }

    let segments: [Segment]
    /// Between one segment and the next.
    static let gap = 0.075

    init(categories: [CategoryStatus]) {
        let total = Double(max(categories.total(\.limit).minor, 1))
        // Small limits still get enough ring to be found and touched.
        let shares = categories.map { max(Double($0.limit.minor) / total, 0.055) }
        let room = 2 * .pi - Self.gap * Double(categories.count)
        let sum = shares.reduce(0, +)
        var angle = 0.0
        segments = zip(categories, shares).map { status, share in
            let length = room * share / max(sum, .ulpOfOne)
            defer { angle += length + Self.gap }
            return Segment(id: status.id, start: angle, end: angle + length, left: max(1 - status.fill, 0), isOver: status.isOver)
        }
    }

    /// The category at the top once the ring has been turned this far.
    func category(under turn: Double) -> UUID? {
        segments.min { abs(Self.wrapped($0.middle + turn)) < abs(Self.wrapped($1.middle + turn)) }?.id
    }

    /// The nearest turn that puts a category at the top.
    func turn(bringing id: UUID?, from turn: Double) -> Double {
        guard let segment = segments.first(where: { $0.id == id }) else { return turn }
        return turn - Self.wrapped(segment.middle + turn)
    }

    /// The same direction, between half a turn back and half a turn on.
    static func wrapped(_ angle: Double) -> Double { angle - 2 * .pi * (angle / (2 * .pi)).rounded() }
}

private struct DialDrawing: View, Animatable {
    let ring: DialRing
    var turn: Double
    var drawn: CGFloat
    @Environment(\.colorScheme) private var scheme

    init(ring: DialRing, turn: Double, drawn: CGFloat) {
        self.ring = ring
        self.turn = turn
        self.drawn = drawn
    }

    nonisolated var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(turn, drawn) }
        set { (turn, drawn) = (newValue.first, newValue.second) }
    }

    /// Room outside the ring for its glow.
    private static let margin: CGFloat = 40

    var body: some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = size.width / 2 - Self.margin - 5
            for segment in ring.segments { draw(segment, in: context, centre: centre, radius: radius) }
        }
        .padding(-Self.margin)
    }

    private func draw(_ segment: DialRing.Segment, in context: GraphicsContext, centre: CGPoint, radius: CGFloat) {
        let place = DialRing.wrapped(segment.middle + turn)
        // 1 with the segment square under the light, 0 once the next one is as close.
        let reach = (segment.end - segment.start) / 2 + DialRing.gap
        let near = max(1 - abs(place) / reach, 0)
        let lift = near * near * (3 - 2 * near)
        let width = 3 + 5 * lift
        // Round ends reach past the angle they are given.
        let cap = Double(width / 2 / radius)
        let (start, end) = (segment.start + turn + cap, segment.end + turn - cap)
        let shown = start + (end - start) * drawn

        func arc(_ from: Double, _ to: Double) -> Path {
            Path { path in
                path.addArc(centre: centre, radius: radius, from: from, to: max(to, from + 0.0001))
            }
        }
        let style = StrokeStyle(lineWidth: width, lineCap: .round)
        guard !segment.isOver else {
            let red = Palette.over.faded(0.55 + 0.45 * lift).color(scheme)
            glow(arc(start, shown), in: context, with: .color(red), width: width, strength: 0.5 * lift)
            context.stroke(arc(start, shown), with: .color(red), style: style)
            return
        }
        context.stroke(arc(start, shown), with: .style(Palette.ink.faded(0.13)), style: style)
        guard segment.left > 0.01 else { return }
        // Spending eats in from both ends, so what is left is always what the light falls on.
        let half = (shown - start) / 2 * segment.left
        let lit = arc((start + shown) / 2 - half, (start + shown) / 2 + half)
        glow(lit, in: context, with: scheme == .dark ? light(centre) : nacre(centre), width: width, strength: lift)
        context.stroke(lit, with: light(centre), style: style)
    }

    private func glow(_ path: Path, in context: GraphicsContext, with shading: GraphicsContext.Shading, width: CGFloat, strength: Double) {
        guard strength > 0.02 else { return }
        let isDark = scheme == .dark
        for (blur, opacity) in [(CGFloat(isDark ? 16 : 12), isDark ? 0.75 : 0.6), (isDark ? 6 : 4, isDark ? 0.55 : 0.6)] {
            var soft = context
            soft.opacity = opacity * strength
            soft.addFilter(.blur(radius: blur))
            soft.stroke(path, with: shading, style: StrokeStyle(lineWidth: width + (isDark ? 4 : 5), lineCap: .round))
        }
    }

    /// The light does not turn with the ring: full at the top, through blue and rose, to a dim grey below.
    private func light(_ centre: CGPoint) -> GraphicsContext.Shading {
        let dim = Palette.ink.faded(0.42)
        guard scheme == .dark else {
            return around(centre, [(Palette.graphite, 0), (Palette.graphite, 0.12), (dim, 0.2), (dim, 0.8), (Palette.graphite, 0.88), (Palette.graphite, 1)])
        }
        return around(centre, [
            (Palette.ink, 0), (Palette.ink, 0.018), (Palette.blue, 0.05), (Palette.rose, 0.11), (dim, 0.2), (dim, 0.8),
            (Palette.rose, 0.89), (Palette.blue, 0.95), (Palette.ink, 0.982), (Palette.ink, 1)
        ])
    }

    /// On white the segment itself stays graphite and the colour is only in what it gives off.
    private func nacre(_ centre: CGPoint) -> GraphicsContext.Shading {
        around(centre, [
            (Palette.blue, 0), (Palette.green, 0.05), (Palette.green, 0.12), (Palette.blue, 0.3), (Palette.blue, 0.7),
            (Palette.rose, 0.88), (Palette.rose, 0.95), (Palette.blue, 1)
        ])
    }

    /// Colours round the ring, measured clockwise from the top.
    private func around(_ centre: CGPoint, _ stops: [(Tone, CGFloat)]) -> GraphicsContext.Shading {
        .conicGradient(
            Gradient(stops: stops.map { .init(color: $0.0.color(scheme), location: $0.1) }), center: centre, angle: .degrees(-90)
        )
    }
}

private extension Path {
    /// Angles run clockwise from the top.
    mutating func addArc(centre: CGPoint, radius: CGFloat, from: Double, to: Double) {
        addArc(
            center: centre, radius: radius, startAngle: .radians(from - .pi / 2), endAngle: .radians(to - .pi / 2), clockwise: false
        )
    }
}

#Preview("Dial") {
    @Previewable @State var selection: UUID?
    let today = Day(2026, 5, 24)
    BudgetDial(
        categories: CategoryStatus.all(in: SeedLedger.make(today: today), month: today.monthKey),
        money: MoneyFormat(currency: .usd), selection: $selection, open: { _ in }
    )
    .padding(Space.edge)
    .frame(maxHeight: .infinity)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
