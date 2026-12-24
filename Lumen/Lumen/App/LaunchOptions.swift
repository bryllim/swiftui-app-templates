#if DEBUG
import SwiftUI

/// The screen states a launch argument or a preview can ask for.
enum StagedState: String, CaseIterable, Sendable {
    case loading, empty, loaded, error
}

/// Debug launch arguments, so any screen in any state is one launch away:
/// `-screen detail -state error -appearance light -lit all -now 2026-03-13T01:20`.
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
        return FixedTime(day, hour: clock.first ?? 21, minute: clock.dropFirst().first ?? 0)
    }

    private var progress: SampleJournal.Progress {
        switch values["lit"] {
        case "none": .none
        case "all": .all
        default: .some
        }
    }

    private var appearance: AppearanceChoice? {
        switch values["appearance"] {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    /// Any staging argument switches to an in-memory journal, so experiments never
    /// touch what is saved on the device.
    @MainActor
    func makeEnvironment() -> AppEnvironment {
        let isStaged = !Set(values.keys).isDisjoint(with: ["state", "lit", "now", "writes"])
        guard isStaged else {
            let app = AppEnvironment.live()
            if let appearance { app.root.stage(appearance) }
            return app
        }
        let app = Self.stage(StagedState(rawValue: values["state"] ?? "") ?? .loaded, time: time, progress: progress,
                             failsWrites: values["writes"] == "fail")
        if let appearance { app.root.stage(appearance) }
        return app
    }

    @MainActor
    static func stage(_ state: StagedState, time: any TimeSource, progress: SampleJournal.Progress = .some,
                      failsWrites: Bool = false) -> AppEnvironment {
        let today = time.dayClock(rolloverHour: LumenSettings().rolloverHour).day(at: time.now)
        let journal = state == .empty ? Journal() : SampleJournal.make(today: today, progress: progress, timeZone: time.timeZone)
        let behaviour: MockHabitRepository.Behaviour = switch state {
        case .loading: .stalled
        case .error: .failingUntil(Date().addingTimeInterval(4))
        case .empty, .loaded: failsWrites ? .failingWrites : .normal
        }
        return AppEnvironment(repository: MockHabitRepository(journal, behaviour: behaviour), time: time)
    }

    /// `-exportIcon YES` draws the app icon into Documents and prints where it went.
    @MainActor
    func exportIconIfAsked() {
        guard values["exportIcon"] == "YES", let png = AppIconArtwork.png() else { return }
        let url = URL.documentsDirectory.appending(path: "AppIcon.png")
        do {
            try png.write(to: url, options: .atomic)
            print("App icon written to \(url.path)")
        } catch {
            print("App icon not written: \(error.localizedDescription)")
        }
    }

    @MainActor
    func route(_ app: AppEnvironment) {
        let today = time.dayClock(rolloverHour: LumenSettings().rolloverHour).day(at: time.now)
        let habit = SampleJournal.habitIDs[Int(values["habit"] ?? "") ?? 0, default: UUID()]
        if values["habit"] != nil { app.router.homeFocus = habit }
        switch values["screen"] {
        case "list": app.router.isHomeList = true
        case "year": app.router.tab = .year
        case "settings": app.router.tab = .settings
        case "detail": app.router.openHabit(habit)
        case "create": app.router.sheet = .create
        case "edit": app.router.sheet = .edit(habit)
        case "arrange": app.router.sheet = .arrange
        case "day": (app.router.tab, app.router.sheet) = (.year, .day(today - 3))
        case "delete":
            let sample = SampleJournal.make(today: today).habit(habit)
            app.router.sheet = .confirmDelete(habit, name: sample?.name ?? "", days: sample?.lightings.count ?? 0)
        default: break
        }
    }
}

extension AppEnvironment {
    var today: Day { time.dayClock(rolloverHour: LumenSettings().rolloverHour).day(at: time.now) }
    var sampleHabitID: Habit.ID { SampleJournal.habitIDs[0, default: UUID()] }
}

/// Dresses a screen for a preview: a staged environment, the palette and a room.
struct PreviewStage<Content: View>: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme
    private var content: (AppEnvironment) -> Content

    init(_ state: StagedState, scheme: ColorScheme = .dark, @ViewBuilder content: @escaping (AppEnvironment) -> Content) {
        _app = State(initialValue: LaunchOptions.stage(state, time: FixedTime(Day(2026, 3, 12), hour: 21)))
        self.scheme = scheme
        self.content = content
    }

    var body: some View {
        content(app)
            .environment(app.router)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Room(brightness: 0.3, warmth: 0.5) }
            .lumenPalette()
            .preferredColorScheme(scheme)
    }
}
#endif
