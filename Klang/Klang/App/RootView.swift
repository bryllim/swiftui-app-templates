import SwiftUI

/// Puts the pieces on top of each other: tabs, then the live session, then sheets over everything.
struct RootView: View {
    @Bindable var model: AppModel
    @Environment(\.motion) private var motion

    private var isCovered: Bool { model.live != nil || model.finished != nil }

    var body: some View {
        ZStack {
            tabs.hiddenFromVoiceOver(isCovered)
            if let live = model.live {
                LiveSessionScreen(viewModel: live, leave: { Task { await model.leaveLive() } }, open: { model.sheet = $0 },
                                  finish: { await model.finishLive() })
                    .transition(cover)
                    .zIndex(1)
            }
            if let finished = model.finished {
                SessionDoneScreen(viewModel: finished, close: { model.closeFinished() })
                    .transition(cover)
                    .zIndex(2)
            }
        }
        .animation(motion.move, value: model.live == nil)
        .animation(motion.move, value: model.finished == nil)
        .klangSheet(item: $model.sheet, detents: detents) { sheet($0) }
        .task { await model.restore() }
    }

    private var cover: AnyTransition { motion.isReduced ? .opacity : .move(edge: .bottom) }

    private var tabs: some View {
        Group {
            switch model.tab {
            case .start:
                StartScreen(viewModel: model.start, version: model.dataVersion, begin: { await model.startSelectedRoutine() },
                            resume: { model.openLive() }, open: { model.sheet = $0 })
            case .log:
                LogScreen(viewModel: model.log, version: model.dataVersion, open: { model.sheet = .session($0) },
                          changed: { model.dataChanged() }, goToStart: { model.tab = .start },
                          startOver: { model.sheet = .startOver })
            case .progress:
                ProgressScreen(viewModel: model.progress, version: model.dataVersion, goToStart: { model.tab = .start },
                               startOver: { model.sheet = .startOver })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(motion.replacement)
        // Pages run on underneath the bar and dissolve there.
        .safeAreaInset(edge: .bottom, spacing: 0) { TabBar(selection: $model.tab, fadesContent: hasPage) }
        .background { Ground() }
        .ignoresSafeArea(.keyboard)
    }

    /// Only pages that scroll need the fade. A panel's button stands right above the bar and would lose its lower edge.
    private var hasPage: Bool {
        switch model.tab {
        case .start: false
        case .log: model.log.state.value != nil
        case .progress: model.progress.state.value != nil
        }
    }

    private func detents(_ route: SheetRoute) -> [SheetDetent] {
        switch route {
        case .runningOrder, .finishEarly, .startOver: [.half, .tall]
        case .routine, .session, .settings: [.tall]
        }
    }

    @ViewBuilder
    private func sheet(_ route: SheetRoute) -> some View {
        switch route {
        case .routine(let id):
            RoutineEditorScreen(viewModel: RoutineEditorViewModel(routineID: id, context: model.context)) { model.dataChanged() }
        case .session(let id):
            SessionDetailScreen(viewModel: SessionReportViewModel(sessionID: id, context: model.context)) { model.dataChanged() }
        case .settings:
            SettingsScreen(viewModel: SettingsViewModel(context: model.context)) { model.dataChanged() }
        case .runningOrder:
            if let live = model.live {
                RunningOrder(viewModel: live, finish: { await model.finishLive() }, finishEarly: { model.sheet = .finishEarly })
            }
        case .finishEarly:
            FinishEarly(session: model.live?.state.value?.session, finish: { await model.finishLive() },
                        discard: { Task { await model.discardLive() } })
        case .startOver:
            StartOverPanel { await model.startOver() }
        }
    }
}

#Preview("App") { RootView(model: AppModel(context: .demo())) }
