import SwiftUI

/// The words under the discs, passing as the pages do.
struct HomeCaptions: View, Animatable {
    var habits: [HomeHabit]
    var today: Day
    var layout: HomeLayout
    var position: CGFloat
    /// Said in place of the usual line for a moment, such as how to light a disc.
    var hint: String?
    /// The amount under the finger while a dial is being turned.
    var liveAmount: Int?
    var isNamePressed: Bool

    nonisolated var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Array(habits.enumerated()), id: \.element.id) { index, habit in
                let offset = CGFloat(index) - position
                if abs(offset) < 0.75 {
                    HomeCaption(habit: habit, line: line(habit), today: today, isPressed: isNamePressed)
                        // Its words don't change while it moves, so they are not laid out again.
                        .equatable()
                        .opacity(max(0, 1 - abs(offset) * 1.9))
                        .blur(radius: abs(offset) * 10)
                        .offset(x: offset * layout.size.width * 0.36)
                }
            }
        }
        .frame(width: layout.size.width, height: max(layout.size.height - layout.captionTop, 0), alignment: .top)
    }

    private func line(_ habit: HomeHabit) -> String {
        if let hint { return hint }
        if let liveAmount, let goal = habit.goal { return "\(liveAmount) of \(goal.amount) \(goal.unit)" }
        return habit.caption
    }
}

/// One habit's name, a line about it, and its week, kept together as one group.
private struct HomeCaption: View, Equatable {
    var habit: HomeHabit
    var line: String
    var today: Day
    var isPressed: Bool

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.habit == b.habit && a.line == b.line && a.today == b.today && a.isPressed == b.isPressed
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(habit.name)
                .textStyle(.display)
                .foregroundStyle(palette.text.color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .opacity(isPressed ? 0.5 : 1)
            Text(line)
                .textStyle(.body)
                .foregroundStyle(palette.textQuiet.color)
                .contentTransition(.numericText())
                .animation(environment.motion(Motion.settle), value: line)
                .padding(.top, 8)
            WeekLights(week: habit.week, today: today, warmth: habit.part.warmth)
                .padding(.top, 34)
        }
        .padding(.horizontal, Metrics.margin)
        .frame(maxWidth: .infinity)
    }
}
