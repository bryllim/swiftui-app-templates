import SwiftUI

/// Every habit as a row, each led by a small moon whose phase is how much is done.
struct HomeList: View {
    var content: HomeContent
    /// 0 to 1 as the list arrives.
    var spread: CGFloat
    var touch: DiscTouch
    /// A habit to scroll to, such as one just added.
    var wanted: Habit.ID?
    var onMoonMoved: (Habit.ID, CGPoint) -> Void
    var onOpen: (HomeHabit) -> Void
    var onPress: (HomeHabit, Bool) -> Void
    var onHeld: (HomeHabit) -> Void
    var onPulledDown: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @State private var hasPulled = false

    nonisolated static let space = "home.stage"

    var body: some View {
        ScrollViewReader { scroller in
            rows
                .onChange(of: wanted) { _, habit in
                    withAnimation(environment.motion(Motion.settle)) { scroller.scrollTo(habit, anchor: .center) }
                }
        }
    }

    private var rows: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(content.habits) { habit in
                    row(habit)
                    if habit.id != content.habits.last?.id { line }
                }
                if !content.resting.isEmpty {
                    Text("Not today")
                        .textStyle(.caption)
                        .foregroundStyle(palette.textQuiet.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 36)
                        .padding(.bottom, 6)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(content.resting) { habit in
                        row(habit)
                        if habit.id != content.resting.last?.id { line }
                    }
                }
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.top, Metrics.small)
            .padding(.bottom, Metrics.wide)
            .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(Self.space)).minY }) { top in
                // Pulled past its top, the list lets go and the discs come back.
                if top > 76, spread >= 0.999, !hasPulled {
                    hasPulled = true
                    onPulledDown()
                } else if top <= 1 {
                    hasPulled = false
                }
            }
        }
        .scrollIndicators(.hidden)
        .mask { EdgeFade() }
    }

    private var line: some View {
        Rectangle().fill(palette.hairline.color).frame(height: 1)
            .padding(.leading, Metrics.moon + Metrics.medium)
    }

    private func row(_ habit: HomeHabit) -> some View {
        HabitRow(habit: habit, today: content.day, touch: touch.id == habit.id ? touch : nil,
                 // The discs of the pager are still on their way here.
                 showsMoon: habit.rest != nil || spread >= 0.999,
                 onOpen: { onOpen(habit) }, onPress: { onPress(habit, $0) }, onHeld: { onHeld(habit) })
            .opacity(habit.rest == nil ? 1 : 0.62)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(Self.space)) }) { frame in
                onMoonMoved(habit.id, CGPoint(x: frame.minX + Metrics.moon / 2, y: frame.midY))
            }
    }
}

private struct HabitRow: View {
    var habit: HomeHabit
    var today: Day
    var touch: DiscTouch?
    var showsMoon: Bool
    var onOpen: () -> Void
    var onPress: (Bool) -> Void
    var onHeld: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Metrics.medium) {
            moon
                .opacity(showsMoon ? 1 : 0)
                .frame(minHeight: Metrics.target)
                .contentShape(.rect.inset(by: -10))
                .onLongPressGesture(minimumDuration: Motion.kindleDuration, maximumDistance: 12, perform: onHeld, onPressingChanged: onPress)
            Button(action: onOpen) {
                HStack(spacing: Metrics.medium) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(habit.name).textStyle(.heading).foregroundStyle(palette.text.color)
                        Text(habit.rest ?? habit.caption).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if habit.rest == nil, !typeSize.isAccessibilitySize {
                        WeekLights(week: habit.week, today: today, warmth: habit.part.warmth, isCompact: true)
                    }
                }
                .padding(.vertical, 18)
            }
            .buttonStyle(PressStyle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(habit.name)
        .accessibilityValue(habit.rest ?? "\(habit.isLit ? "Done" : "Not done"), \(habit.caption)")
        .accessibilityHint(habit.isLit ? "Marks it as not done" : "Marks it as done")
        .accessibilityAction { onHeld() }
        .accessibilityAction(named: "Open details", onOpen)
    }

    @ViewBuilder
    private var moon: some View {
        let filling: LightDisc.Filling = habit.goal == nil ? .flood : .phase
        if let touch {
            LightDisc(diameter: Metrics.moon, warmth: habit.part.warmth, level: touch.level ?? habit.progress, filling: filling, flare: touch.flare)
        } else {
            SettledDisc(diameter: Metrics.moon, warmth: habit.part.warmth, level: habit.progress, filling: filling)
        }
    }
}

/// Lets content dissolve at the top and bottom of a scroll view instead of being cut.
struct EdgeFade: View {
    var top: CGFloat = 14
    var bottom: CGFloat = 40

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
        }
        // Halos may spill sideways.
        .padding(.horizontal, -60)
    }
}
