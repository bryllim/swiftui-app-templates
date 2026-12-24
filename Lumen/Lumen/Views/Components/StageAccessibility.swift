import SwiftUI

/// The stage as VoiceOver sees it: one control for the habit in the middle.
struct StageAccessibility: ViewModifier {
    var habit: HomeHabit?
    var page: Int
    var count: Int
    var onToggle: (HomeHabit) -> Void
    var onOpen: (HomeHabit) -> Void
    var onStep: (Int) -> Void
    var onAdjust: (Int) -> Void

    func body(content: Content) -> some View {
        if let habit {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(habit.name)
                .accessibilityValue("\(habit.isLit ? "Done" : "Not done"), \(habit.caption), \(page + 1) of \(count)")
                .accessibilityHint(habit.isLit ? "Marks it as not done" : "Marks it as done")
                .accessibilityAction { onToggle(habit) }
                .accessibilityAction(named: "Open details") { onOpen(habit) }
                .accessibilityAction(named: "Next habit") { onStep(1) }
                .accessibilityAction(named: "Previous habit") { onStep(-1) }
                .accessibilityScrollAction { edge in
                    if edge == .trailing { onStep(1) }
                    if edge == .leading { onStep(-1) }
                }
                .modifier(CountAdjustment(isCounted: habit.goal != nil, onAdjust: onAdjust))
        } else {
            content
        }
    }
}

private struct CountAdjustment: ViewModifier {
    var isCounted: Bool
    var onAdjust: (Int) -> Void

    func body(content: Content) -> some View {
        if isCounted {
            content.accessibilityAdjustableAction { onAdjust($0 == .increment ? 1 : -1) }
        } else {
            content
        }
    }
}
