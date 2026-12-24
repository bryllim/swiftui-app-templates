import SwiftUI

/// The three tabs, the floating bar, and whatever is open over them.
struct RootView: View {
    let launch: Launch

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var router: AppRouter
    @State private var notices: NoticeViewModel
    @State private var home: HomeViewModel
    @State private var month: MonthViewModel
    @State private var budgets: BudgetsViewModel
    @State private var activity: ActivityViewModel
    @State private var saves = 0

    init(launch: Launch) {
        self.launch = launch
        let (repository, clock) = (launch.repository, launch.clock)
        _router = State(initialValue: AppRouter(tab: launch.tab, showsMonth: launch.showsMonth, sheet: launch.sheet))
        _notices = State(initialValue: NoticeViewModel(repository: repository))
        _home = State(initialValue: HomeViewModel(repository: repository, clock: clock))
        _month = State(initialValue: MonthViewModel(repository: repository, clock: clock))
        _budgets = State(initialValue: BudgetsViewModel(repository: repository, clock: clock))
        _activity = State(initialValue: ActivityViewModel(repository: repository, clock: clock))
    }

    var body: some View {
        content
            .frame(maxWidth: launch.width ?? .infinity)
            .frame(maxWidth: .infinity)
            .background { Rectangle().fill(Palette.ground).ignoresSafeArea() }
            .preferredColorScheme(launch.appearance)
            .onChange(of: scenePhase) { _, phase in
                // The date may have moved on while the app was away.
                if phase == .active { refresh() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                refresh()
            }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG
        if launch.showsGallery { PearlGallery() } else { app }
        #else
        app
        #endif
    }

    private var app: some View {
        ZStack {
            tabs
                .hiddenFromVoiceOver(router.sheet != nil || router.showsMonth)
            if router.showsMonth {
                MonthScreen(model: month, open: open, onActionFailed: sayNotSaved, onClose: { showMonth(false) })
                    .hiddenFromVoiceOver(router.sheet != nil)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
            if let route = router.sheet {
                SheetScrim(onClose: closeSheet).transition(.opacity)
                sheet(route)
                    .id(route)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom))
            }
        }
        .sensoryFeedback(Haptic.saved, trigger: saves)
    }

    // MARK: Tabs

    private var tabs: some View {
        ZStack {
            switch router.tab {
            case .home:
                HomeScreen(model: home, open: open, openMonth: { showMonth(true) })
            case .budgets:
                BudgetsScreen(model: budgets, open: open)
            case .activity:
                ActivityScreen(model: activity, open: open, onDeleted: notices.offerUndo, onActionFailed: sayNotSaved)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingBar(selection: $router.tab) { open(.transaction(nil)) }
        }
        .overlay(alignment: .bottom) { noticeBar }
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    @ViewBuilder
    private var noticeBar: some View {
        ZStack {
            if let notice = notices.notice {
                NoticeBar(notice: notice) { Task { await notices.undo() } }
                    .padding(.horizontal, Space.edge)
                    .padding(.bottom, FloatingBar.height + 30)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: notice.id) {
                        AccessibilityNotification.Announcement(notice.sentence).post()
                        try? await Task.sleep(for: .seconds(notice.canUndo ? 6 : 3.5))
                        if !Task.isCancelled { notices.dismiss(notice.id) }
                    }
            }
        }
        .motion(.surface, value: notices.notice)
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheet(_ route: SheetRoute) -> some View {
        let (repository, clock) = (launch.repository, launch.clock)
        switch route {
        case .transaction(let id):
            TransactionSheet(
                model: TransactionEditorViewModel(repository: repository, clock: clock, editing: id),
                onClose: closeSheet, onSaved: saved,
                onDeleted: { transaction in
                    closeSheet()
                    notices.offerUndo(of: transaction)
                }
            )
        case .category(let id):
            CategorySheet(
                model: CategoryEditorViewModel(repository: repository, clock: clock, editing: id),
                onClose: closeSheet, onSaved: saved, onOpenEntry: { open(.transaction($0)) }
            )
        case .bill(let id):
            BillSheet(
                model: BillEditorViewModel(repository: repository, clock: clock, editing: id),
                onClose: closeSheet, onSaved: saved
            )
        case .goal(let id):
            GoalSheet(
                model: GoalEditorViewModel(repository: repository, editing: id),
                onClose: closeSheet, onSaved: saved
            )
        case .savings(let id):
            SavingsSheet(
                model: SavingsViewModel(repository: repository, clock: clock, goalID: id),
                onClose: closeSheet, onEdit: { open(.goal(id)) }
            )
        case .plan:
            PlanSheet(
                model: PlanEditorViewModel(repository: repository, clock: clock),
                onClose: closeSheet, onSaved: saved
            )
        }
    }

    private func open(_ route: SheetRoute) {
        withAnimation(Motion.surface.animation(reduced: reduceMotion)) { router.open(route) }
    }

    private func showMonth(_ isShown: Bool) {
        withAnimation(Motion.surface.animation(reduced: reduceMotion)) { router.showsMonth = isShown }
    }

    private func closeSheet() {
        withAnimation(Motion.surface.animation(reduced: reduceMotion)) { router.closeSheet() }
    }

    private func saved() {
        saves += 1
        closeSheet()
    }

    private func sayNotSaved() {
        notices.say("Not saved. Nothing was changed.")
    }

    private func refresh() {
        Task {
            await home.refresh()
            await month.refresh()
            await budgets.refresh()
            await activity.refresh()
        }
    }
}

private extension View {
    /// Takes a covered screen out of VoiceOver's reach, children included.
    func hiddenFromVoiceOver(_ isHidden: Bool) -> some View {
        accessibilityElement(children: isHidden ? .ignore : .contain).accessibilityHidden(isHidden)
    }
}
