import SwiftUI

/// What the finger is doing to one disc, on top of what is saved.
struct DiscTouch: Hashable, Sendable {
    var id: Habit.ID?
    /// The level the light is heading for, while it differs from the saved one.
    var level: Double?
    var focus = UnitPoint.center
    var flare: Double = 0
}

/// Every due habit as a disc, somewhere between the pager and its place in the list.
///
/// `Animatable`, because each disc's centre, size and tilt are all worked out from
/// `position` and `spread`. Animated one by one they would drift apart.
struct HomeField: View, Animatable {
    var habits: [HomeHabit]
    var layout: HomeLayout
    /// The page in the middle, with fractions while it is moving.
    var position: CGFloat
    /// 0 is the pager, 1 is the list.
    var spread: CGFloat
    var touch: DiscTouch
    var dial: DialTurn?
    var moons: [Habit.ID: CGPoint]
    var isEverythingLit: Bool

    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(position, spread) }
        set { (position, spread) = (newValue.first, newValue.second) }
    }

    var body: some View {
        ZStack {
            ForEach(Array(habits.enumerated()), id: \.element.id) { index, habit in
                let offset = CGFloat(index) - position
                // Drawing a disc's picture takes longer than a frame, so an ordinary day has them all
                // made at the start. A very long one makes them three ahead.
                if habits.count <= 12 || abs(offset) < 3.1 || spread > 0 { disc(habit, index: index, offset: offset) }
            }
        }
        // Once the list has arrived its own rows take over, because they can scroll.
        .opacity(spread >= 0.999 ? 0 : 1)
        .allowsHitTesting(false)
    }

    private func disc(_ habit: HomeHabit, index: Int, offset: CGFloat) -> some View {
        let s = min(max(spread, 0), 1)
        let home = layout.center(ofPage: index, at: position)
        let away = moons[habit.id] ?? CGPoint(x: Metrics.margin + Metrics.moon / 2, y: layout.size.height)
        let nearness = max(0, 1 - abs(offset))
        let size = layout.diameter * (HomeLayout.neighbour + (1 - HomeLayout.neighbour) * nearness)
        let level = level(of: habit)
        let isTouched = touch.id == habit.id
        let diameter = size + (Metrics.moon - size) * s
        let warmth = habit.part.warmth
        return ZStack {
            if nearness > 0.01 {
                Group {
                    if isEverythingLit {
                        SettledCorona(warmth: warmth, diameter: diameter, strength: palette.isDark ? 0.5 : 0.3, drawnAt: layout.diameter)
                            .transition(.opacity)
                    }
                    BreathingHalo(diameter: diameter, warmth: warmth, level: level, drawnAt: layout.diameter)
                }
                .opacity(nearness * (1 - s))
            }
            if isTouched {
                LightDisc(diameter: diameter, warmth: warmth, level: level, filling: habit.goal == nil ? .flood : .phase,
                          focus: touch.focus, flare: touch.flare)
            } else {
                SettledDisc(diameter: diameter, warmth: warmth, level: level, filling: habit.goal == nil ? .flood : .phase,
                            drawnAt: layout.diameter, turn: -min(max(offset, -1), 1) * 90 * (1 - s))
            }
            if let goal = habit.goal, nearness > 0.01 {
                DialMarks(goal: goal.amount, value: isTouched ? dial?.value ?? Double(habit.amount) : Double(habit.amount),
                          radius: layout.dialRadius, warmth: warmth, isHeld: isTouched && dial != nil)
                    .opacity(pow(nearness, 3) * max(0, 1 - s * 3))
            }
        }
        // Still bright enough at the edge of the screen to read as a sphere.
        .opacity(0.82 + 0.18 * max(nearness, s))
        .position(x: home.x + (away.x - home.x) * s, y: home.y + (away.y - home.y) * s)
    }

    private func level(of habit: HomeHabit) -> Double {
        guard touch.id == habit.id else { return habit.progress }
        if let dial { return dial.value / Double(dial.goal) }
        return touch.level ?? habit.progress
    }
}

/// One point round the edge for each glass or minute, and a bead to turn them by.
struct DialMarks: View {
    var goal: Int
    var value: Double
    var radius: CGFloat
    var warmth: Double
    var isHeld: Bool

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        let dot: CGFloat = goal > 24 ? 2 : 3
        let temperature = palette.temperature(warmth)
        ZStack {
            Canvas { context, size in
                let middle = CGPoint(x: size.width / 2, y: size.height / 2)
                for index in 0..<goal {
                    let angle = Double(index) / Double(goal) * 2 * .pi
                    let point = CGPoint(x: middle.x + sin(angle) * radius, y: middle.y - cos(angle) * radius)
                    let isReached = Double(index) <= value && value > 0
                    let color = isReached ? (palette.isDark ? temperature.face : palette.text) : palette.outline
                    context.fill(Path(ellipseIn: CGRect(x: point.x - dot / 2, y: point.y - dot / 2, width: dot, height: dot)),
                                 with: .color(color.opacity(isReached ? 1 : 0.7).color))
                }
            }
            .frame(width: radius * 2 + 12, height: radius * 2 + 12)
            bead(temperature).offset(y: -radius).rotationEffect(.degrees(value / Double(goal) * 360))
        }
        .animation(environment.motion(Motion.follow), value: value)
        .animation(environment.motion(Motion.tap), value: isHeld)
    }

    private func bead(_ temperature: Temperature) -> some View {
        Circle()
            .fill(palette.isDark ? temperature.core.color : palette.text.color)
            .frame(width: 10, height: 10)
            .scaleEffect(isHeld ? 1.7 : 1)
            .shadow(color: temperature.glow.opacity(palette.isDark ? 0.9 : 0).color, radius: isHeld ? 12 : 6)
    }
}
