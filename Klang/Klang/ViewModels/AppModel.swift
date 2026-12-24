import Foundation
import Observation

enum AppTab: String, CaseIterable, Hashable, Sendable {
    case start, log, progress

    var title: String {
        switch self {
        case .start: "Today"
        case .log: "Log"
        case .progress: "Progress"
        }
    }
}

/// Everything that can slide up over a screen.
enum SheetRoute: Hashable, Identifiable, Sendable {
    case routine(Routine.ID?)
    case session(Session.ID)
    case settings
    /// The running order of the live session.
    case runningOrder
    case finishEarly
    /// Asks before leaving a damaged log behind.
    case startOver

    var id: Self { self }
}

/// Owns navigation and the long-lived view models. Knows when data changed; does not know how anything looks.
@MainActor
@Observable
final class AppModel {
    var tab: AppTab = .start
    var sheet: SheetRoute?
    private(set) var live: LiveSessionViewModel?
    /// A session that was just finished and is being admired.
    private(set) var finished: SessionReportViewModel?
    /// Bumped whenever stored data changes. Screens reload when it does.
    private(set) var dataVersion = 0

    let start: StartViewModel
    let log: LogViewModel
    let progress: ProgressViewModel
    let context: AppContext

    init(context: AppContext) {
        self.context = context
        start = StartViewModel(context: context)
        log = LogViewModel(context: context)
        progress = ProgressViewModel(context: context)
    }

    /// On launch, a session touched in the last few hours opens by itself. An older one waits on the Today screen.
    func restore() async {
        guard live == nil, let active = try? await context.repository.activeSession(),
              active.isFresh(at: context.now()) else { return }
        openLive()
    }

    func startSelectedRoutine() async {
        if await start.begin() { openLive() }
    }

    func openLive() {
        guard live == nil else { return }
        live = LiveSessionViewModel(context: context)
    }

    /// Puts the session down without ending it.
    func leaveLive() async {
        await live?.leave()
        live = nil
        dataChanged()
    }

    func finishLive() async {
        sheet = nil
        guard let live else { return }
        if let id = await live.finish() {
            finished = SessionReportViewModel(sessionID: id, context: context)
            self.live = nil
        } else if live.state.isEmpty {
            // Nothing was lifted, so there is nothing to admire.
            self.live = nil
        }
        dataChanged()
    }

    func discardLive() async {
        sheet = nil
        guard let live, await live.discard() else { return }
        self.live = nil
        dataChanged()
    }

    func closeFinished() {
        finished = nil
        tab = .start
    }

    func showFinished(_ id: Session.ID) {
        finished = SessionReportViewModel(sessionID: id, context: context)
    }

    /// Leaves a damaged log behind, kept under another name, and opens an empty one. Returns false if that couldn't be
    /// done, in which case nothing has changed.
    func startOver() async -> Bool {
        do {
            try await context.repository.startOver()
        } catch RepositoryError.stillReadable {
            // It opens after all, so what is in it is shown instead.
        } catch {
            return false
        }
        await start.load()
        await log.load()
        await progress.load()
        dataChanged()
        return true
    }

    func dataChanged() { dataVersion += 1 }
}
