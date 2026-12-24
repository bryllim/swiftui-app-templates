import SwiftUI

/// Every limit on one ring, turned to the category being read, and every goal as a pearl that grows.
struct BudgetsScreen: View {
    let model: BudgetsViewModel
    let open: (SheetRoute) -> Void

    var body: some View {
        content
            .task { await model.run() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            BudgetsSkeleton()
        case .empty:
            MessagePage {
                StateMessage(
                    mood: .waiting, fillsPage: true,
                    title: "No limits yet",
                    message: "Give a category a monthly limit to see how much of it is left.",
                    actionTitle: "Set a groceries limit",
                    action: { open(.category(Category.groceries.id)) }
                )
            }
        case .loaded(let snapshot):
            BudgetsContent(snapshot: snapshot, open: open)
        case .failed(let failure):
            MessagePage {
                FailureMessage(failure: failure, retry: model.load, startOver: model.startOver)
            }
        }
    }
}

private struct BudgetsContent: View {
    let snapshot: BudgetsSnapshot
    let open: (SheetRoute) -> Void
    @State private var selection: UUID?

    private var money: MoneyFormat { snapshot.money }
    /// Only categories with a limit have a place on the ring.
    private var limited: [CategoryStatus] { snapshot.categories.filter { $0.limit > .zero } }
    private var chosen: CategoryStatus? { limited.first { $0.id == selection } ?? limited.first }

    var body: some View {
        Page(horizon: 0.55) {
            HStack {
                Text("Budgets").typeStyle(.label).accessibilityAddTraits(.isHeader)
                Spacer()
                if snapshot.canAddCategory {
                    IconButton(.plus, label: "Add a category") { open(.category(nil)) }
                }
            }
            .frame(minHeight: Space.target)
            .padding(.leading, Space.edge)
            .padding(.trailing, Space.edge - 10)
            .padding(.top, 4)

            if let chosen {
                BudgetDial(categories: limited, money: money, selection: $selection) { open(.category($0)) }
                    .frame(maxWidth: 420)
                    .padding(.horizontal, Space.edge)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 26)
                Text(pace(chosen))
                    .typeStyle(.body)
                    .foregroundStyle(Palette.inkSoft)
                    .multilineTextAlignment(.center)
                    .contentTransition(.opacity)
                    .motion(.count, value: chosen)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .top)
                    .padding(.horizontal, Space.edge)
                    .padding(.top, 30)
            }
            VStack(alignment: .leading, spacing: 0) {
                categories
                goals
            }
            .padding(.horizontal, Space.edge)
        }
    }

    /// Compares what has gone with what an even month would have used by today.
    private func pace(_ status: CategoryStatus) -> String {
        let spent = "\(money.string(max(status.spent, .zero))) of \(money.string(status.limit)) spent."
        let even = Money(Int(Double(status.limit.minor) * snapshot.monthProgress))
        return "\(spent)\nAn even pace would be \(money.string(even)) by today."
    }

    // MARK: Categories

    @ViewBuilder
    private var categories: some View {
        SectionHeading(title: "Categories", detail: assignment)
        ForEach(snapshot.categories) { status in
            Button { open(.category(status.id)) } label: { CategoryLine(status: status, money: money) }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens the category")
            if status.id != snapshot.categories.last?.id { RowRule() }
        }
    }

    private var assignment: String {
        let unassigned = snapshot.unassigned
        if unassigned == .zero { return "The limits add up to exactly what the month has." }
        return unassigned.isNegative
            ? "The limits add up to \(money.string(unassigned.magnitude)) more than the month has."
            : "\(money.string(unassigned)) of the month isn't in any category."
    }

    // MARK: Goals

    @ViewBuilder
    private var goals: some View {
        SectionHeading(title: "Goals", detail: savings)
        if !snapshot.goals.isEmpty {
            GoalShelf(goals: snapshot.goals, money: money) { open(.savings($0.id)) }.padding(.top, 20)
        }
        Button("Start a goal") { open(.goal(nil)) }
            .buttonStyle(.secondaryAction)
            .padding(.top, 28)
    }

    private var savings: String {
        if snapshot.goals.isEmpty { return "Name something to save for and move money in as you go." }
        return snapshot.savingsWaiting > .zero
            ? "\(money.string(snapshot.savingsWaiting)) is set aside this month and waiting to go in."
            : "This month's savings are all in."
    }
}

private struct BudgetsSkeleton: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                Text("Budgets").typeStyle(.label).skeletonText().frame(minHeight: Space.target).padding(.top, 4)
                Circle()
                    .inset(by: 5)
                    .stroke(Palette.skeleton, lineWidth: 3)
                    .overlay {
                        VStack(spacing: 0) {
                            Circle().fill(Palette.skeleton).frame(width: 28, height: 28).padding(.bottom, 26)
                            SkeletonBlock(width: 180, height: 44, radius: 12).padding(.bottom, 20)
                            Text(verbatim: "left in Groceries").typeStyle(.body, maximumScale: 1.6).skeletonText()
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 26)
                VStack(spacing: 0) {
                    Text(verbatim: "$334.75 of $440.00 spent.").typeStyle(.body).skeletonText()
                    Text(verbatim: "An even pace would be $340.65.").typeStyle(.body).skeletonText()
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
                SkeletonHeading(title: "Categories", detail: "$44.42 of the month isn't in any category.")
                SkeletonRows(count: 4)
            }
            .padding(.horizontal, Space.edge)
            .skeleton()
        }
        .scrollDisabled(true)
    }
}

#if DEBUG
private struct BudgetsPreview: View {
    let state: DemoState

    var body: some View {
        BudgetsScreen(model: BudgetsViewModel(repository: state.repository(), clock: .fixed(DemoState.day))) { _ in }
    }
}

#Preview("Loaded") { BudgetsPreview(state: .loaded) }
#Preview("Loaded, dark") { BudgetsPreview(state: .loaded).preferredColorScheme(.dark) }
#Preview("Loading") { BudgetsPreview(state: .loading) }
#Preview("Empty") { BudgetsPreview(state: .empty) }
#Preview("Failed") { BudgetsPreview(state: .failed) }
#endif
