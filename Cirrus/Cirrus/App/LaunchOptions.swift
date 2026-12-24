#if DEBUG
import SkyEngine
import SwiftUI

/// The screen states a launch argument or a preview can ask for.
enum StagedState: String, CaseIterable, Sendable {
    case loading, empty, loaded, error
    /// The weather could not be renewed, and an older copy is on show.
    case stale
    /// One place's weather is missing among others that arrived.
    case partial
    /// The file of places cannot be made sense of, so trying again never helps.
    case damaged
}

/// Where the app opens.
enum StagedScreen: String, CaseIterable, Sendable {
    case home, detail, places, arrange, undo, search, settings, startOver
}

/// Debug launch arguments, so any sky and any screen is one launch away:
/// `-screen detail -state loaded -weather storm -now 2026-06-21T19:30 -place lisbon -ahead 5 -appearance dark`.
struct LaunchOptions {
    private var values: [String: String] = [:]

    init(arguments: [String]) {
        for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") && index + 1 < arguments.count {
            values[String(argument.dropFirst())] = arguments[index + 1]
        }
    }

    /// Any city in the list, by its id.
    private var place: Place { (SamplePlaces.known + CityList.bundled).first { $0.id == values["place"] } ?? SamplePlaces.lisbon }
    private var screen: StagedScreen { StagedScreen(rawValue: values["screen"] ?? "") ?? .home }

    var scheme: ColorScheme? {
        switch values["appearance"] {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    /// `-now` is read on the clock of the place on show.
    private var time: any TimeSource {
        let parts = (values["now"] ?? "").split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
        guard parts.count >= 3 else { return SystemTime() }
        let clock = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts.count > 3 ? parts[3] : 12, minute: parts.count > 4 ? parts[4] : 0)
        return place.calendar.date(from: clock).map { FixedTime(now: $0) } ?? SystemTime()
    }

    /// Any staging argument keeps everything in memory, so experiments never touch what is saved on the phone.
    @MainActor
    func makeEnvironment(plates: PlateStore = .standard()) -> AppEnvironment {
        guard !Set(values.keys).isDisjoint(with: ["state", "weather", "now", "place", "ahead", "writes"]) else { return .live() }
        let app = Self.stage(StagedState(rawValue: values["state"] ?? "") ?? .loaded, screen: screen, weather: values["weather"].flatMap(StagedWeather.init), time: time, place: place, failsWriting: values["writes"] == "fail", plates: plates)
        if let ahead = values["ahead"].flatMap(Double.init) {
            Task {
                while app.home.state.value == nil { try? await Task.sleep(for: .milliseconds(20)) }
                app.home.travel(to: app.home.now.addingTimeInterval(ahead * 3600))
            }
        }
        return app
    }

    @MainActor
    static func stage(_ state: StagedState, screen: StagedScreen = .home, weather: StagedWeather? = nil, time: any TimeSource, place: Place = SamplePlaces.lisbon, failsWriting: Bool = false,
                      plates: PlateStore = .standard()) -> AppEnvironment {
        var places = SamplePlaces.all(on: time.now)
        if !places.contains(where: { $0.id == place.id }) { places.insert(place, at: 0) }
        let atlas = Atlas(places: state == .empty ? [] : places, openID: place.id), old = time.now.addingTimeInterval(-20 * 60)
        // On the first screen it is the weather that is slow or missing. On the others it is what the app has stored.
        let isHome = screen == .home || screen == .detail, recovers = Date().addingTimeInterval(4)
        let behaviour: MockForecastProvider.Behaviour = switch state {
        case .loading: .stalled
        case .error: .failingUntil(recovers)
        case .stale: .failingUntil(.distantFuture)
        case .empty, .loaded, .partial, .damaged: .normal
        }
        let last = state == .stale ? weather.map { MockForecastProvider.make($0, for: place, now: old) } ?? SampleForecastProvider.make(for: place, now: old) : nil
        let repository = MockAtlasRepository(atlas, failsReadingUntil: state == .damaged ? .distantFuture : state == .error && !isHome && screen != .search ? recovers : .distantPast,
                                             failure: state == .damaged ? .unreadable : .unavailable, failsWriting: failsWriting, stalls: state == .loading && !isHome && screen != .search, last: last)
        let cities = MockCityList(failsUntil: state == .error ? recovers : .distantPast, stalls: state == .loading)
        let provider = MockForecastProvider(unreachable: state == .partial ? [places[1].id] : [], weather: weather, behaviour: behaviour)
        return AppEnvironment(repository: repository, provider: provider, cities: cities, time: time, plates: plates)
    }

    @MainActor
    func route(_ app: AppEnvironment) { Self.route(app, to: screen, query: values["query"] ?? "") }

    @MainActor
    static func route(_ app: AppEnvironment, to screen: StagedScreen, query: String = "") {
        let router = app.router
        switch screen {
        case .home: break
        case .detail: router.opensDetail = true
        case .places: router.showsPlaces = true
        case .arrange, .undo:
            router.showsPlaces = true
            Task {
                while app.places.rows.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                if screen == .arrange { app.places.isArranging = true } else { await app.places.delete(app.places.rows[1].id) }
            }
        case .search:
            router.showsPlaces = true
            router.sheet = .search
            app.search.query = query
        case .settings: router.sheet = .settings
        case .startOver: router.sheet = .startOver
        }
    }
}

/// Dresses the app for a preview.
struct PreviewStage: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme

    init(_ state: StagedState = .loaded, screen: StagedScreen = .home, weather: StagedWeather? = nil, hour: Double = 12, query: String = "", scheme: ColorScheme = .dark) {
        // Midsummer's day in Lisbon, an hour ahead of Greenwich.
        let now = Date(timeIntervalSince1970: 1_781_996_400 + hour * 3600)
        let app = LaunchOptions.stage(state, screen: screen, weather: weather, time: FixedTime(now: now))
        LaunchOptions.route(app, to: screen, query: query)
        _app = State(initialValue: app)
        self.scheme = scheme
    }

    var body: some View { RootView(app: app).preferredColorScheme(scheme) }
}
#endif
