import SwiftUI

/// What is left to spend. One figure in the light at the top of the page, the line that led to it,
/// then where it is and what is still coming out of it.
struct HomeScreen: View {
    let model: HomeViewModel
    let open: (SheetRoute) -> Void
    let openMonth: () -> Void

    var body: some View {
        content
            .task { await model.run() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            HomeSkeleton()
        case .empty:
            MessagePage {
                StateMessage(
                    mood: .waiting, fillsPage: true,
                    title: "Nothing to show yet",
                    message: "Add what comes in each month and Pearl works out what is left to spend.",
                    actionTitle: "Set up this month",
                    action: { open(.plan) }
                )
            }
        case .loaded(let snapshot):
            HomeContent(model: model, snapshot: snapshot, open: open, openMonth: openMonth)
        case .failed(let failure):
            MessagePage {
                FailureMessage(failure: failure, retry: model.load, startOver: model.startOver)
            }
        }
    }
}

private struct HomeContent: View {
    let model: HomeViewModel
    let snapshot: HomeSnapshot
    let open: (SheetRoute) -> Void
    let openMonth: () -> Void

    private var outlook: MonthOutlook { snapshot.outlook }

    var body: some View {
        Page(horizon: outlook.pace.horizon) {
            topBar
            HomeFigure(story: model.story(in: snapshot), money: snapshot.money)
                .padding(.horizontal, Space.edge)
                .padding(.top, 40)
            SpendingLine(
                series: snapshot.series, money: snapshot.money, pace: outlook.pace,
                readingDay: model.readingDay, onRead: model.read, onStep: model.step, onRelease: model.stopReading
            )
            .frame(height: 236)
            .padding(.top, 20)
            SpendingAxis(month: snapshot.series.month, today: outlook.today)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 0) {
                categories
                bills
            }
            .padding(.horizontal, Space.edge)
        }
    }

    private var topBar: some View {
        HStack {
            Button(action: openMonth) {
                HStack(spacing: 4) {
                    Text(outlook.month.name).typeStyle(.label)
                    Icon(.right, size: 16).foregroundStyle(Palette.inkSoft)
                }
                .frame(minHeight: Space.target)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Opens the month day by day")
            Spacer()
            IconButton(.plan, label: "This month's plan") { open(.plan) }
        }
        .padding(.leading, Space.edge)
        .padding(.trailing, Space.edge - 10)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var categories: some View {
        if !snapshot.categories.isEmpty {
            SectionHeading(title: "Categories")
            ForEach(snapshot.categories) { status in
                Button { open(.category(status.id)) } label: { CategoryRow(status: status, money: snapshot.money) }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Opens the limit")
            }
        }
    }

    @ViewBuilder
    private var bills: some View {
        if !snapshot.upcoming.isEmpty {
            SectionHeading(title: "Coming up", detail: "Already set aside.")
            BillTimeline(bills: snapshot.upcoming, money: snapshot.money) { open(.bill($0.id)) }
        }
    }
}

/// The figure and the words either side of it. All three change in place while the line is read.
private struct HomeFigure: View {
    let story: HomeStory
    let money: MoneyFormat
    @State private var width: CGFloat = 320
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(story.lead)
                .typeStyle(.label)
                .foregroundStyle(Palette.inkSoft)
                .contentTransition(.opacity)
            FigureText(money: story.amount, format: money, width: width, isOver: story.isOver)
                .padding(.top, 14)
            Text(story.detail)
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .contentTransition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
                // Holds two lines, so the page never shifts as the words change.
                .frame(maxWidth: 340, minHeight: typeSize.isAccessibilitySize ? nil : 50, alignment: .topLeading)
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .motion(.count, value: story)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .combine)
    }
}

/// The same shapes, unfilled.
private struct HomeSkeleton: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(verbatim: "May").typeStyle(.label).skeletonText()
                    Spacer()
                    Circle().fill(Palette.skeleton).frame(width: 24, height: 24)
                }
                .frame(minHeight: Space.target)
                .padding(.top, 4)
                Text(verbatim: "Left to spend").typeStyle(.label).skeletonText().padding(.top, 40)
                SkeletonBlock(width: 250, height: 56, radius: 14).padding(.top, 18)
                Text(verbatim: "$33.85 of it is for today.\n$107.40 ahead of plan.")
                    .typeStyle(.body)
                    .skeletonText()
                    .frame(maxWidth: 340, minHeight: 50, alignment: .topLeading)
                    .padding(.top, 18)
                GeometryReader { proxy in
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 26))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height - 22))
                    }
                    .stroke(Palette.skeleton, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .frame(height: 262)
                .padding(.horizontal, -Space.edge)
                .padding(.top, 20)
                SkeletonHeading(title: "Categories")
                SkeletonRows(count: 4)
            }
            .padding(.horizontal, Space.edge)
            .skeleton()
        }
        .scrollDisabled(true)
    }
}

#if DEBUG
private struct HomePreview: View {
    let state: DemoState
    var scenario = SeedLedger.Scenario.steady

    var body: some View {
        HomeScreen(
            model: HomeViewModel(repository: state.repository(scenario: scenario), clock: .fixed(DemoState.day)),
            open: { _ in }, openMonth: {}
        )
    }
}

#Preview("Loaded") { HomePreview(state: .loaded).preferredColorScheme(.dark) }
#Preview("Over") { HomePreview(state: .loaded, scenario: .over).preferredColorScheme(.dark) }
#Preview("Loading") { HomePreview(state: .loading) }
#Preview("Empty") { HomePreview(state: .empty) }
#Preview("Failed") { HomePreview(state: .failed) }
#endif
