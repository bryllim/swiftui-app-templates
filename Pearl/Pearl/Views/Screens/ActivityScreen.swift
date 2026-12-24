import SwiftUI

/// Everything that moved, newest first. Dates stand in the margin and stay in view while their day passes.
struct ActivityScreen: View {
    let model: ActivityViewModel
    let open: (SheetRoute) -> Void
    let onDeleted: (Transaction) -> Void
    let onActionFailed: () -> Void

    var body: some View {
        content
            .task { await model.run() }
            .onChange(of: model.actionFailed) { _, failed in if failed { onActionFailed() } }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ActivitySkeleton()
        case .empty:
            MessagePage {
                StateMessage(
                    mood: .waiting, fillsPage: true,
                    title: "Nothing here yet",
                    message: "What you spend, get back and get paid is listed here by day.",
                    actionTitle: "Add the first entry",
                    action: { open(.transaction(nil)) }
                )
            }
        case .loaded(let snapshot):
            ActivityContent(model: model, snapshot: snapshot, open: open, onDeleted: onDeleted)
        case .failed(let failure):
            MessagePage {
                FailureMessage(failure: failure, retry: model.load, startOver: model.startOver)
            }
        }
    }
}

private struct ActivityContent: View {
    @Bindable var model: ActivityViewModel
    let snapshot: ActivitySnapshot
    let open: (SheetRoute) -> Void
    let onDeleted: (Transaction) -> Void

    @State private var isSearchOpen = false
    @FocusState private var isSearching: Bool

    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                topBar
                ChoiceRow(options: ActivityViewModel.Filter.allCases, selection: $model.filter, title: \.rawValue)
                    .padding(.top, 6)
                if model.isNarrowed, snapshot.matchCount > 0 { matches.padding(.top, 14) }
            }
            .padding(.horizontal, Space.edge)

            if snapshot.months.isEmpty { noMatches } else { list }
        }
        .onAppear { isSearchOpen = !model.query.isEmpty }
    }

    // MARK: Top

    private var topBar: some View {
        ZStack {
            if isSearchOpen {
                HStack(spacing: 4) {
                    InputField(prompt: "Note, category or amount", text: $model.query, icon: .search, submitLabel: .search, isFocused: $isSearching)
                    IconButton(.close, label: "Close search") { setSearch(open: false) }.padding(.trailing, -10)
                }
                .transition(.blurred)
            } else {
                HStack {
                    Text("Activity").typeStyle(.label).accessibilityAddTraits(.isHeader)
                    Spacer()
                    IconButton(.search, label: "Search") { setSearch(open: true) }.padding(.trailing, -10)
                }
                .transition(.blurred)
            }
        }
        .frame(minHeight: 48)
        .motion(.touch, value: isSearchOpen)
        .padding(.top, 4)
    }

    private func setSearch(open isOpen: Bool) {
        isSearchOpen = isOpen
        isSearching = isOpen
        if !isOpen { model.query = "" }
    }

    private var matches: some View {
        Text(snapshot.matchCount == 1 ? "1 entry" : "\(snapshot.matchCount) entries")
            .typeStyle(.body)
            .foregroundStyle(Palette.inkSoft)
            .contentTransition(.numericText())
            .motion(.count, value: snapshot.matchCount)
    }

    private var noMatches: some View {
        StateMessage(
            mood: .waiting,
            title: "No match",
            message: model.query.trimmed.isEmpty
                ? "There's nothing of that kind so far."
                : "Nothing here mentions \u{201C}\(model.query.trimmed)\u{201D}.",
            actionTitle: "Show everything",
            action: {
                model.clearSearch()
                setSearch(open: false)
            }
        )
        .padding(.top, 72)
    }

    // MARK: Days

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(snapshot.months) { month in
                MonthMark(group: month, money: snapshot.money)
                    .padding(.horizontal, Space.edge)
                    .padding(.top, 34)
                    .padding(.bottom, 6)
                ForEach(month.days) { day in
                    DayBlock(group: day, today: model.today) {
                        ForEach(day.items) { item in
                            SwipeRow(
                                leading: DayGutter.width,
                                onEdit: { open(.transaction(item.id)) },
                                onDelete: { delete(item) }
                            ) {
                                TransactionRow(item: item, money: snapshot.money)
                            }
                        }
                    }
                }
            }
        }
        .motion(.surface, value: snapshot.matchCount)
    }

    private func delete(_ item: TransactionItem) {
        Task {
            if let removed = await model.delete(item) { onDeleted(removed) }
        }
    }
}

/// A month's name and what went out in it.
private struct MonthMark: View {
    let group: ActivitySnapshot.MonthGroup
    let money: MoneyFormat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(group.month.name).typeStyle(.title)
            Spacer(minLength: 0)
            if group.spent > .zero {
                Text("\(money.string(group.spent)) spent").typeStyle(.caption).foregroundStyle(Palette.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct ActivitySkeleton: View {
    var body: some View {
        Page {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Activity").typeStyle(.label).skeletonText()
                    Spacer()
                    Circle().fill(Palette.skeleton).frame(width: 24, height: 24)
                }
                .frame(minHeight: 48)
                .padding(.top, 4)
                HStack(spacing: 24) {
                    ForEach(ActivityViewModel.Filter.allCases) { filter in
                        Text(filter.rawValue).typeStyle(.label).lineLimit(1).skeletonText()
                    }
                }
                .frame(minHeight: Space.target)
                .padding(.top, 6)
                Text(verbatim: "May").typeStyle(.title).skeletonText().padding(.top, 34).padding(.bottom, 6)
                ForEach(0..<4, id: \.self) { day in
                    HStack(alignment: .top, spacing: 0) {
                        SkeletonBlock(width: 30, height: 26, radius: 7)
                            .frame(width: DayGutter.width - Space.edge, alignment: .leading)
                            .padding(.top, 15)
                        SkeletonRows(count: day == 0 ? 2 : 1 + day % 2, hasIcons: false)
                    }
                    .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, Space.edge)
            .skeleton()
        }
        .scrollDisabled(true)
    }
}

#if DEBUG
private struct ActivityPreview: View {
    let state: DemoState
    var query = ""

    var body: some View {
        let model = ActivityViewModel(repository: state.repository(), clock: .fixed(DemoState.day))
        ActivityScreen(model: model, open: { _ in }, onDeleted: { _ in }, onActionFailed: {})
            .onAppear { model.query = query }
    }
}

#Preview("Loaded") { ActivityPreview(state: .loaded) }
#Preview("No match") { ActivityPreview(state: .loaded, query: "submarine") }
#Preview("Loading") { ActivityPreview(state: .loading) }
#Preview("Empty") { ActivityPreview(state: .empty) }
#Preview("Failed") { ActivityPreview(state: .failed) }
#endif
