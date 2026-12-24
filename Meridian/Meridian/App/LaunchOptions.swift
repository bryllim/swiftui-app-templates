#if DEBUG
import SwiftUI

/// The screen states a launch argument or a preview can ask for.
enum StagedState: String, CaseIterable, Sendable {
    case loading, empty, loaded
    /// Recovers by itself after a while.
    case error
    /// Never recovers. The file has to be put aside, and with `stuck` even that fails.
    case unreadable, stuck
}

/// Where in the first sample trip to stand.
enum StagedMoment: String, CaseIterable, Sendable {
    /// Twelve days before, with things still to do.
    case before
    /// The evening before, everything done.
    case ready
    /// The morning of the train to Kyoto.
    case during
    /// Two days after coming home.
    case after

    /// Days from the start of the trip, and the time in the place the traveller is.
    fileprivate func date(start: Day) -> Date {
        let home = Atlas.place("london")?.zone ?? .gmt, away = Atlas.place("tokyo")?.zone ?? .gmt
        return switch self {
        case .before: (start - SampleTrips.daysAhead).at(9, 41, in: home)
        case .ready: (start - 1).at(20, 10, in: home)
        case .during: (start + 4).at(9, 41, in: away)
        case .after: (start + 9).at(9, 41, in: home)
        }
    }
}

/// Every sheet a launch argument can open, with the screen it lies over.
private enum StagedSheet {
    static func find(_ name: String, item: TripItem.ID) -> (tab: AppTab, sheets: [Sheet])? {
        switch name {
        case "trips": (.now, [.trips])
        case "trip-new": (.now, [.tripForm(nil)])
        case "trip-edit": (.now, [.trips, .tripForm(SampleTrips.japanID)])
        case "item": (.plan, [.item(item)])
        case "item-new": (.plan, [.itemForm(nil, on: nil)])
        case "item-edit": (.plan, [.item(item), .itemForm(item, on: nil)])
        case "papers": (.now, [.papers])
        case "thing": (.pack, [.thing(SampleTrips.thingID, bag: nil)])
        case "thing-new": (.pack, [.thing(nil, bag: nil)])
        case "bag": (.pack, [.bag(SampleTrips.bagID)])
        case "money": (.now, [.money])
        case "expense": (.now, [.money, .expense(SampleTrips.expenseID)])
        case "expense-new": (.now, [.money, .expense(nil)])
        case "convert": (.now, [.money, .converter])
        case "settings": (.now, [.settings])
        case "start-over": (.now, [.startOver])
        default: nil
        }
    }

    static func item(_ name: String?) -> TripItem.ID {
        switch name {
        case "train": SampleTrips.trainID
        case "stay": SampleTrips.stayID
        case "place": SampleTrips.placeID
        case "reservation": SampleTrips.unbookedID
        default: SampleTrips.flightID
        }
    }

    static func trip(_ name: String?) -> Trip.ID? {
        switch name {
        case "japan": SampleTrips.japanID
        case "lisbon": SampleTrips.lisbonID
        case "patagonia": SampleTrips.patagoniaID
        default: nil
        }
    }
}

/// Debug launch arguments, so any screen in any state is one launch away:
/// `-screen plan -state loaded -when during -appearance light`.
struct LaunchOptions {
    private var values: [String: String] = [:]

    init(arguments: [String]) {
        for (index, argument) in arguments.enumerated() where argument.hasPrefix("-") && index + 1 < arguments.count {
            values[String(argument.dropFirst())] = arguments[index + 1]
        }
    }

    /// Any staging argument switches to trips in memory, so experiments never touch what is saved on the phone.
    @MainActor
    func makeEnvironment() -> AppEnvironment {
        let isStaged = !Set(values.keys).isDisjoint(with: ["state", "when", "writes", "trip"])
        let app = isStaged
            ? Self.stage(StagedState(rawValue: values["state"] ?? "") ?? .loaded, when: StagedMoment(rawValue: values["when"] ?? "") ?? .before,
                         failsWrites: values["writes"] == "fail")
            : AppEnvironment.live()
        if let appearance = values["appearance"].flatMap(Settings.Appearance.init) { app.root.stage(appearance) }
        app.desk.chosen = StagedSheet.trip(values["trip"])
        switch values["screen"] {
        case "plan": app.root.tab = .plan
        case "pack": app.root.tab = .pack
        case let name?:
            guard let (tab, sheets) = StagedSheet.find(name, item: StagedSheet.item(values["item"])) else { break }
            app.root.tab = tab
            sheets.forEach(app.root.show)
        case nil: break
        }
        return app
    }

    @MainActor
    static func stage(_ state: StagedState, when: StagedMoment = .before, today: Day = SystemTime().today, failsWrites: Bool = false) -> AppEnvironment {
        var logbook = state == .empty ? Logbook() : SampleTrips.make(today: today)
        if when != .before { logbook.finishPreparing() }
        let behaviour: MockTripRepository.Behaviour = switch state {
        case .loading: .stalled
        case .error: .failingUntil(Date().addingTimeInterval(4))
        case .unreadable: .unreadable
        case .stuck: .stuck
        case .empty, .loaded: failsWrites ? .failingWrites : .normal
        }
        let time = ShiftedTime(startingAt: when.date(start: today + SampleTrips.daysAhead), zone: Atlas.place("london")?.zone ?? .gmt)
        return AppEnvironment(repository: MockTripRepository(logbook, behaviour: behaviour), time: time)
    }
}

private extension Logbook {
    /// Books, collects and packs everything on the first trip.
    mutating func finishPreparing() {
        guard !trips.isEmpty else { return }
        for index in trips[0].items.indices where trips[0].items[index].needsBooking { trips[0].items[index].isBooked = true }
        for index in trips[0].papers.indices { trips[0].papers[index].isReady = true }
        for bag in trips[0].bags.indices {
            for index in trips[0].bags[bag].things.indices { trips[0].bags[bag].things[index].isPacked = true }
        }
    }
}

/// Dresses the app for a preview, in any state and at any moment of the trip.
struct PreviewStage: View {
    @State private var app: AppEnvironment
    private var scheme: ColorScheme

    init(_ tab: AppTab, _ state: StagedState = .loaded, when: StagedMoment = .before, sheets: [Sheet] = [], trip: Trip.ID? = nil, scheme: ColorScheme = .dark) {
        let app = LaunchOptions.stage(state, when: when)
        app.root.tab = tab
        app.desk.chosen = trip
        sheets.forEach(app.root.show)
        _app = State(initialValue: app)
        self.scheme = scheme
    }

    var body: some View { RootView(app: app).meridianPalette().preferredColorScheme(scheme) }
}
#endif
