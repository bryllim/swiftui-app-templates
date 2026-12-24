#if DEBUG
import SwiftUI

/// The screen states a launch argument or a preview can ask for.
enum StagedState: String, CaseIterable, Sendable {
    case loading, empty, loaded, error, damaged
}

/// Debug launch arguments, so any screen in any state is one launch away.
///
/// - `-screen home|choose|garden|patterns|projects|settings`, or a sheet: `session|note|project|new|filter|startover`
/// - `-state loading|empty|loaded|error|damaged`. `error` works again when retried; `damaged` only once it is started over.
/// - `-appearance dark|light`
/// - `-now 2026-12-24T16:30` starts the clock there. It runs on from it.
/// - `-minutes 45` sets the dial.
/// - `-run 14:20` is that far into a session, `-pause 14:20` is paused there, `-rest 3:12` is on a break,
///   and `-finish 25` has just finished one.
/// - `-only 4` narrows the garden to the fifth sample project, which has few sessions. `-only none` narrows it to
///   one that has none.
/// - `-today empty` leaves out today's sessions.
/// - `-hour 15` reads that hour in Patterns.
/// - `-writes fail` refuses every save.
/// - `-exportIcon YES` draws the app icon, pale and dark, into Documents and prints where they went.
struct LaunchOptions {
    private var values: [String: String] = [:]

    init(arguments: [String]) {
        for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") && index + 1 < arguments.count {
            values[String(argument.dropFirst())] = arguments[index + 1]
        }
    }

    private var time: any TimeSource {
        guard let text = values["now"] else { return SystemTime() }
        let parts = text.split(separator: "T")
        guard let day = parts.first.flatMap({ Day(isoString: String($0)) }) else { return SystemTime() }
        let clock = parts.dropFirst().first?.split(separator: ":").compactMap { Int($0) } ?? []
        return ShiftedTime(startingAt: Date(day, hour: clock.first ?? 16, minute: clock.dropFirst().first ?? 0))
    }

    /// Any staging argument switches to a garden in memory, so experiments never touch what is saved.
    @MainActor
    func makeEnvironment() -> AppEnvironment {
        let staging: Set = ["state", "now", "minutes", "run", "pause", "rest", "finish", "only", "today", "writes"]
        // A sheet about one session or project needs the samples to be there.
        let needsSamples = ["session", "note", "project"].contains(values["screen"])
        let app = staging.isDisjoint(with: values.keys) && !needsSamples ? AppEnvironment.live() : staged()
        if let appearance = AppearanceChoice(rawValue: values["appearance"] ?? "") { app.appearance.stage(appearance) }
        route(app)
        return app
    }

    @MainActor
    private func staged() -> AppEnvironment {
        let time = time, state = StagedState(rawValue: values["state"] ?? "") ?? .loaded
        var garden = state == .empty ? Garden() : SampleGarden.make(now: time.now, timeZone: time.timeZone)
        if values["today"] == "empty" {
            let midnight = Date(Ledger(sessions: [], timeZone: time.timeZone).day(of: time.now), hour: 0, timeZone: time.timeZone)
            garden.sessions.removeAll { $0.startedAt >= midnight }
        }
        let minutes = values["minutes"].flatMap(Int.init) ?? 25
        garden.settings.focusMinutes = minutes
        if let project = garden.chosen {
            garden.running = running(project, minutes: minutes, now: time.now)
        }
        if values["only"] == "none" { garden.projects.append(Self.unused) }
        let behaviour: MockGardenRepository.Behaviour = switch state {
        case .loading: .stalled
        case .error: .failingAtFirst(.milliseconds(1_500))
        case .damaged: .damaged
        case .empty, .loaded: values["writes"] == "fail" ? .failingWrites : .normal
        }
        let app = AppEnvironment(repository: MockGardenRepository(garden, behaviour: behaviour), time: time)
        // While loading there is nothing to name, and the sheet is only its outline.
        let latest = garden.sessions.last?.id ?? UUID()
        if values["screen"] == "session" { (app.router.place, app.router.sheet) = (.garden, .session(latest)) }
        if values["screen"] == "note" { app.router.sheet = .note(latest) }
        return app
    }

    private static let unused = Project(name: "Garden shed", dailyAim: 30, stone: .long)

    private func running(_ project: Project.ID, minutes: Int, now: Date) -> Running? {
        func seconds(_ key: String) -> TimeInterval? {
            guard let parts = values[key]?.split(separator: ":").compactMap({ Double($0) }), let whole = parts.first else { return nil }
            return whole * 60 + (parts.count > 1 ? parts[1] : 0)
        }
        let length = Double(minutes) * 60
        if let given = seconds("run") { return Running(kind: .focus(project), planned: length, startedAt: now.addingTimeInterval(-given)) }
        if let given = seconds("rest") { return Running(kind: .rest(isLong: false), planned: 300, startedAt: now.addingTimeInterval(-given)) }
        if let given = seconds("finish") { return Running(kind: .focus(project), planned: given, startedAt: now.addingTimeInterval(-given)) }
        if let given = seconds("pause") {
            var running = Running(kind: .focus(project), planned: length, startedAt: now.addingTimeInterval(-given))
            running.pause(at: now)
            return running
        }
        return nil
    }

    @MainActor
    private func route(_ app: AppEnvironment) {
        let project = SampleGarden.projects[0].id
        switch values["screen"] {
        case "choose": app.router.isChoosingProject = true
        // Set where the samples are made.
        case "session", "note": break
        case "project": (app.router.place, app.router.sheet) = (.projects, .project(.edit(project)))
        case "new": (app.router.place, app.router.sheet) = (.projects, .project(.create))
        case "filter": (app.router.place, app.router.sheet) = (.garden, .gardenFilter)
        case "startover": app.router.sheet = .startOver
        case let name?: app.router.place = Place(rawValue: name) ?? .home
        case nil: break
        }
        if let only = values["only"] {
            let id = only == "none" ? Self.unused.id : Int(only).flatMap { SampleGarden.projects.indices.contains($0) ? SampleGarden.projects[$0].id : nil }
            Task { await app.garden.show(only: id) }
        }
        app.patterns.hour = values["hour"].flatMap(Int.init).map { min(max($0, 0), 23) }
    }

    @MainActor
    func exportIconIfAsked() {
        guard values["exportIcon"] == "YES" else { return }
        for (name, isDark) in [("AppIcon", false), ("AppIconDark", true)] {
            let url = URL.documentsDirectory.appending(path: "\(name).png")
            do {
                try AppIconArtwork.png(isDark: isDark)?.write(to: url)
                print("App icon written to \(url.path)")
            } catch {
                print("The app icon could not be written: \(error.localizedDescription)")
            }
        }
    }
}

/// Dresses a screen for a preview: a staged environment and the palette.
struct PreviewStage<Content: View>: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme
    private var content: (AppEnvironment) -> Content

    init(_ state: StagedState, scheme: ColorScheme = .dark, arguments: [String] = [], @ViewBuilder content: @escaping (AppEnvironment) -> Content) {
        let options = LaunchOptions(arguments: ["-state", state.rawValue, "-now", "2026-03-12T16:30"] + arguments)
        _app = State(initialValue: options.makeEnvironment())
        self.scheme = scheme
        self.content = content
    }

    var body: some View {
        content(app)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .basaltPalette()
            .preferredColorScheme(scheme)
            .task { await app.focus.observe() }
    }
}
#endif
