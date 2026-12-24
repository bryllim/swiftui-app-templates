import SwiftUI

/// Choosing a mood by moving the glass through it. Across is how pleasant, up is how much energy, and glass,
/// light and name all change under the finger.
struct MoodPad: View {
    let mood: Mood?
    /// Reports the mixture under a moving finger, and nil when it lifts.
    let pass: (MoodBlend?) -> Void
    let choose: (Mood) -> Void

    /// Nil until a mood has been chosen or a finger is down.
    @State private var point: MapPoint?
    @State private var isDragging = false
    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.colorScheme) private var scheme

    /// - Parameter point: Starts with a finger already down at this place. For previews.
    init(mood: Mood?, point: MapPoint? = nil, pass: @escaping (MoodBlend?) -> Void = { _ in }, choose: @escaping (Mood) -> Void) {
        self.mood = mood
        self.pass = pass
        self.choose = choose
        _point = State(initialValue: point ?? mood?.place)
        _isDragging = State(initialValue: point != nil)
    }

    /// Where the glass waits before a mood is chosen: out of the way of all six names.
    private static let rest = MapPoint(x: 0.47, y: 0.98)
    private var hovered: Mood? { point.map { MoodBlend(at: $0).nearest } }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let glass = min(236, size.height * 0.62)
            ZStack {
                LensField(center: point ?? Self.rest, glass: glass * 0.30)
                names(in: size, glass: glass)
                GlassDrop(
                    poise: point.map { isDragging ? .mood(MoodBlend(at: $0)) : GlassDrop.mood(MoodBlend(at: $0).nearest) } ?? .waiting,
                    size: glass, place: MapPoint(x: position(in: size, glass: glass).x / size.width, y: 0.66), light: light(at: point ?? Self.rest),
                    isHeld: isDragging
                )
                .scaleEffect(isDragging ? 1.07 : 1)
                .position(position(in: size, glass: glass))
                .allowsHitTesting(false)
                LensField(center: point ?? Self.rest, glass: glass * 0.30, isInside: true)
                if let hovered { chosenName(hovered, in: size, glass: glass) }
            }
            .background {
                // At night the horizon is at its brightest right behind the lower label.
                if scheme == .dark {
                    LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.62), .init(color: .black.opacity(0.36), location: 0.95)], startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(in: size, glass: glass))
        }
        .sensoryFeedback(.selection, trigger: hovered)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mood")
        .accessibilityValue(mood.map { Spoken.sentences($0.name, $0.meaning) } ?? "Not chosen")
        .accessibilityAdjustableAction { direction in step(direction == .increment ? 1 : -1) }
    }

    /// Every mood by name at its own place. Each makes way as the glass, or the large name with it, comes close.
    private func names(in size: CGSize, glass: CGFloat) -> some View {
        let here = position(in: size, glass: glass), large = namePlace(in: size, glass: glass)
        return ZStack {
            ForEach(Mood.allCases) { mood in
                let place = position(of: mood.place, in: size, glass: glass)
                // Measured from the end of the word nearest the glass.
                let fromGlass = hypot(max(0, abs(place.x - here.x) - 34), place.y - here.y + glass * 0.03)
                let fromName = point == nil ? 1 : smoothstep(0.7, 1.3, hypot((place.x - large.x) / 110, (place.y - large.y) / 40))
                Text(mood.name)
                    .opacity(mood == hovered ? 0 : smoothstep(glass * 0.33, glass * 0.44, fromGlass) * fromName)
                    .position(place)
            }
        }
        .typeset(.aside)
        .foregroundStyle(shades.strong.opacity(0.80))
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func chosenName(_ mood: Mood, in size: CGSize, glass: CGFloat) -> some View {
        Text(mood.name)
            .typeset(.question)
            .foregroundStyle(shades.strong)
            .fixedSize()
            .id(mood)
            .transition(.haze)
            .position(namePlace(in: size, glass: glass))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .allowsHitTesting(false)
    }

    /// Under the glass, or over it when there's no room below.
    private func namePlace(in size: CGSize, glass: CGFloat) -> CGPoint {
        let here = position(in: size, glass: glass)
        let below = here.y + glass * 0.30 + 24, above = here.y - glass * 0.36 - 22
        return CGPoint(x: min(size.width - 84, max(84, here.x)), y: below < size.height - 14 ? below : above)
    }

    // MARK: Moving

    /// The light stays where it is while the glass moves under it, so the reflection slides round.
    private func light(at point: MapPoint) -> CGPoint {
        let toward = CGPoint(x: 0.18 - point.x, y: -0.55 - point.y * 0.6)
        let length = hypot(toward.x, toward.y)
        return CGPoint(x: toward.x / length * 0.97, y: toward.y / length * 0.97)
    }

    /// Map places are spread over the part of the pad where the glass fits whole.
    private func room(_ size: CGSize, _ glass: CGFloat) -> CGRect {
        CGRect(origin: .zero, size: size).insetBy(dx: glass * 0.20, dy: glass * 0.20)
    }

    private func position(in size: CGSize, glass: CGFloat) -> CGPoint { position(of: point ?? Self.rest, in: size, glass: glass) }

    private func position(of point: MapPoint, in size: CGSize, glass: CGFloat) -> CGPoint {
        let room = room(size, glass)
        return CGPoint(x: room.minX + point.x * room.width, y: room.minY + point.y * room.height)
    }

    private func drag(in size: CGSize, glass: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let room = room(size, glass)
                let next = MapPoint(
                    x: min(1, max(0, (value.location.x - room.minX) / room.width)),
                    y: min(1, max(0, (value.location.y - room.minY) / room.height))
                )
                move(Motion.glass) {
                    isDragging = true
                    point = next
                }
                pass(MoodBlend(at: next))
            }
            .onEnded { _ in if let hovered { settle(on: hovered) } }
    }

    private func settle(on mood: Mood) {
        move(Motion.settle) {
            isDragging = false
            point = mood.place
        }
        pass(nil)
        choose(mood)
    }

    private func step(_ by: Int) {
        let moods = Mood.allCases
        let next = mood.map { (($0.index + by) + moods.count) % moods.count } ?? 0
        settle(on: moods[next])
    }
}

/// A field of fine points with the glass lying on it. Those around the glass are pushed aside. Those under it
/// are seen through it, larger, further apart and curving away at the edge, which is what shows that the
/// glass is bending anything at all.
private struct LensField: View, Animatable {
    var center: MapPoint
    /// Radius of the glass.
    let glass: CGFloat
    /// Draws the points seen through the glass, to go over it, instead of the ones around it.
    var isInside = false
    @Shades private var shades

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(center.x, center.y) }
        set { center = MapPoint(x: newValue.first, y: newValue.second) }
    }

    private static let gap = 21.0

    var body: some View {
        Canvas { context, size in
            let inset = glass / 0.30 * 0.20
            // The glass sits a little above the middle of its own frame, to leave room for its shadow.
            let middle = CGPoint(
                x: inset + center.x * (size.width - inset * 2), y: inset + center.y * (size.height - inset * 2) - glass * 0.10
            )
            for y in stride(from: Self.gap / 2, to: size.height, by: Self.gap) {
                for x in stride(from: (size.width.truncatingRemainder(dividingBy: Self.gap)) / 2, through: size.width, by: Self.gap) {
                    let offset = CGSize(width: x - middle.x, height: y - middle.y)
                    let distance = max(0.001, hypot(offset.width, offset.height)) / glass
                    if isInside { seen(offset, distance, middle, context) } else { around(offset, distance, middle, size, context) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func around(_ offset: CGSize, _ distance: Double, _ middle: CGPoint, _ size: CGSize, _ context: GraphicsContext) {
        let push = 1 + 0.62 * exp(-pow(distance / 1.15, 2)), near = exp(-pow(distance / 2.6, 2))
        let x = middle.x + offset.width, y = middle.y + offset.height
        let edge = smoothstep(0, 0.16, min(x, size.width - x) / size.width) * smoothstep(0, 0.12, min(y, size.height - y) / size.height)
        dot(CGPoint(x: middle.x + offset.width * push, y: middle.y + offset.height * push), 0.7 + near * 0.5, (0.13 + near * 0.30) * edge, context)
    }

    private func seen(_ offset: CGSize, _ distance: Double, _ middle: CGPoint, _ context: GraphicsContext) {
        guard distance < 0.86 else { return }
        // Larger in the middle, squeezed together towards the edge.
        let reach = sin(distance / 0.86 * .pi / 2) * 0.74, spread = reach / distance
        dot(
            CGPoint(x: middle.x + offset.width * spread, y: middle.y + offset.height * spread),
            1.35 - reach * 0.7, 0.26 * (1 - smoothstep(0.42, 0.72, reach)), context
        )
    }

    private func dot(_ point: CGPoint, _ radius: Double, _ opacity: Double, _ context: GraphicsContext) {
        context.fill(
            Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(shades.strong.opacity(opacity))
        )
    }
}

#Preview("Between two moods") {
    MoodPad(mood: .bright, point: MapPoint(x: 0.5, y: 0.18)) { _ in }
        .frame(height: 380)
        .background { AuraView(blend: MoodBlend(at: MapPoint(x: 0.5, y: 0.18)), isHeld: true) }
}

#Preview("Mood pad") {
    @Previewable @State var mood: Mood? = .tender
    MoodPad(mood: mood) { mood = $0 }
        .frame(height: 380)
        .background { AuraView(blend: MoodBlend(mood ?? .clear)) }
}
