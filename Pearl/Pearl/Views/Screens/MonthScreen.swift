import SwiftUI

/// One month as pearls, a day to each. The day being read is the figure at the top.
struct MonthScreen: View {
    let model: MonthViewModel
    let open: (SheetRoute) -> Void
    let onActionFailed: () -> Void
    let onClose: () -> Void

    var body: some View {
        content
            // Laid over the page rather than above it, so the light reaches the top of the screen.
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 48) }
            .overlay(alignment: .top) { topBar }
            .background { Rectangle().fill(Palette.ground).ignoresSafeArea() }
            .accessibilityAction(.escape, onClose)
            .task { await model.run() }
            .onChange(of: model.actionFailed) { _, failed in if failed { onActionFailed() } }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            IconButton(.left, label: "Back", action: onClose)
            Text(model.month.name)
                .typeStyle(.label, maximumScale: 1.8)
                .lineLimit(1)
                .contentTransition(.opacity)
                .motion(.count, value: model.month)
                .accessibilityAddTraits(.isHeader)
                .padding(.leading, 4)
            Spacer(minLength: 8)
            if model.state.value != nil {
                IconButton(.left, label: "Previous month", action: model.goBack)
                    .disabled(!model.canGoBack)
                    .opacity(model.canGoBack ? 1 : 0.3)
                IconButton(.right, label: "Next month", action: model.goForward)
                    .disabled(!model.canGoForward)
                    .opacity(model.canGoForward ? 1 : 0.3)
            }
        }
        .padding(.horizontal, Space.edge - 10)
        .padding(.top, 4)
        .foregroundStyle(Palette.ink)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            MonthSkeleton()
        case .empty:
            MessagePage {
                StateMessage(
                    mood: .waiting, fillsPage: true,
                    title: "Nothing spent yet",
                    message: "Once something is spent, the month shows here day by day against the plan.",
                    actionTitle: "Add the first entry",
                    action: { open(.transaction(nil)) }
                )
            }
        case .loaded(let snapshot):
            MonthContent(model: model, snapshot: snapshot, open: open)
        case .failed(let failure):
            MessagePage {
                FailureMessage(failure: failure, retry: model.load, startOver: model.startOver)
            }
        }
    }
}

private struct MonthContent: View {
    let model: MonthViewModel
    let snapshot: MonthSnapshot
    let open: (SheetRoute) -> Void

    @State private var width: CGFloat = 320

    private var money: MoneyFormat { snapshot.money }
    private var point: MonthSeries.Point? { snapshot.series.point(on: model.selectedDay) }

    var body: some View {
        Page(horizon: snapshot.pace.horizon * 0.7) {
            VStack(alignment: .leading, spacing: 0) {
                if let point { readout(point) }
                MonthBeads(
                    series: snapshot.series, money: money, selection: model.selectedDay,
                    onSelect: model.select, onStep: model.step
                )
                .padding(.horizontal, -8)
                .padding(.top, 34)
                Text(summary)
                    .typeStyle(.body)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)
                dayEntries
                bills
            }
            .padding(.horizontal, Space.edge)
        }
    }

    // MARK: Readout

    private func readout(_ point: MonthSeries.Point) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(point.day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .typeStyle(.label)
                .foregroundStyle(Palette.inkSoft)
                .contentTransition(.opacity)
            FigureText(money: point.spent.magnitude, format: money, width: width).padding(.top, 14)
            Text(comparison(point))
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .contentTransition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 26)
        .motion(.count, value: point)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .combine)
    }

    private func comparison(_ point: MonthSeries.Point) -> String {
        if point.spent.isNegative { return "Came back that day." }
        return "Spent. An even day is \(money.string(max(snapshot.series.plannedShare, .zero)))."
    }

    private var summary: String {
        guard let last = snapshot.series.points.last else { return "" }
        let name = model.month.name
        let amount = money.string(last.level.magnitude)
        if snapshot.isCurrentMonth {
            return last.level.isNegative ? "\(name) is \(amount) over so far." : "\(name) has \(amount) left so far."
        }
        return last.level.isNegative ? "\(name) ended \(amount) over." : "\(name) ended with \(amount) left."
    }

    // MARK: Below the pearls

    @ViewBuilder
    private var dayEntries: some View {
        let entries = snapshot.entriesByDay[model.selectedDay] ?? []
        SectionHeading(
            title: "That day",
            detail: entries.isEmpty ? "Nothing went out." : nil
        )
        ForEach(entries) { item in
            Button { open(.transaction(item.id)) } label: { TransactionRow(item: item, money: money) }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens the entry")
            if item.id != entries.last?.id { RowRule(inset: 0) }
        }
    }

    @ViewBuilder
    private var bills: some View {
        let toCome = snapshot.bills.filter { !$0.isPaid }
        SectionHeading(title: "Bills", detail: billsDetail(toCome))
        ForEach(snapshot.bills) { status in
            BillRow(
                status: status, money: money,
                onTogglePaid: snapshot.isCurrentMonth ? { Task { await model.togglePaid(status) } } : nil,
                onEdit: { open(.bill(status.id)) }
            )
            if status.id != snapshot.bills.last?.id { RowRule() }
        }
        if snapshot.isCurrentMonth {
            Button("Add a bill") { open(.bill(nil)) }
                .buttonStyle(.secondaryAction)
                .padding(.top, 16)
        }
    }

    private func billsDetail(_ toCome: [BillStatus]) -> String {
        if snapshot.bills.isEmpty {
            return snapshot.isCurrentMonth
                ? "Rent, phone, anything monthly. Bills are set aside before anything is counted as left."
                : "None were paid this month."
        }
        if !snapshot.isCurrentMonth { return "\(money.string(snapshot.bills.total(\.amount))) paid, outside the line above." }
        return toCome.isEmpty
            ? "All paid for \(model.month.name)."
            : "\(money.string(toCome.total(\.amount))) still to come, already set aside."
    }
}

private struct MonthSkeleton: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "Sunday, May 24").typeStyle(.label).skeletonText().padding(.top, 26)
                SkeletonBlock(width: 220, height: 56, radius: 14).padding(.top, 18)
                Text(verbatim: "Spent. An even day is $39.49.").typeStyle(.body).skeletonText().padding(.top, 18)
                LazyVGrid(columns: Array(repeating: GridItem(spacing: 0), count: 7), spacing: 0) {
                    ForEach(0..<35, id: \.self) { day in
                        Circle().fill(Palette.skeleton)
                            .frame(width: CGFloat(12 + (day * 7) % 18), height: 54)
                    }
                }
                .padding(.horizontal, -8)
                .padding(.top, 54)
                SkeletonHeading(title: "That day")
                SkeletonRows(count: 2, hasIcons: false)
            }
            .padding(.horizontal, Space.edge)
            .skeleton()
        }
        .scrollDisabled(true)
    }
}

#if DEBUG
private struct MonthPreview: View {
    let state: DemoState
    var scenario = SeedLedger.Scenario.steady

    var body: some View {
        MonthScreen(
            model: MonthViewModel(repository: state.repository(scenario: scenario), clock: .fixed(DemoState.day)),
            open: { _ in }, onActionFailed: {}, onClose: {}
        )
    }
}

#Preview("Loaded") { MonthPreview(state: .loaded) }
#Preview("Over") { MonthPreview(state: .loaded, scenario: .over).preferredColorScheme(.dark) }
#Preview("Loading") { MonthPreview(state: .loading) }
#Preview("Empty") { MonthPreview(state: .empty) }
#Preview("Failed") { MonthPreview(state: .failed) }
#endif
