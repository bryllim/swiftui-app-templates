import SwiftUI

/// Goals side by side, each a pearl inside the size it is growing to.
struct GoalShelf: View {
    let goals: [Goal]
    let money: MoneyFormat
    let open: (Goal) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let pearl: CGFloat = 124

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 32) { ForEach(goals) { goal($0) } }
        } else {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 28) { ForEach(goals) { goal($0).frame(width: Self.pearl) } }
                    .padding(.horizontal, Space.edge)
                    .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .padding(.horizontal, -Space.edge)
        }
    }

    private func goal(_ goal: Goal) -> some View {
        Button { open(goal) } label: {
            VStack(alignment: .leading, spacing: 0) {
                GrowingPearl(progress: goal.progress).frame(width: Self.pearl, height: Self.pearl)
                Text(goal.name)
                    .typeStyle(.label)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 18)
                Text(detail(goal))
                    .typeStyle(.caption)
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.leading)
                    .padding(.top, 4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int(goal.progress * 100)) percent")
        .accessibilityHint("Opens the goal")
    }

    private func detail(_ goal: Goal) -> String {
        goal.isReached
            ? "\(money.string(goal.saved, .whole)), all saved"
            : "\(money.string(goal.saved, .whole)) of \(money.string(goal.target, .whole))"
    }
}

#Preview("Shelf") {
    GoalShelf(goals: SeedLedger.make(today: Day(2026, 5, 24)).goals, money: MoneyFormat(currency: .usd)) { _ in }
        .padding(Space.edge)
        .foregroundStyle(Palette.ink)
        .background(Palette.ground)
}
