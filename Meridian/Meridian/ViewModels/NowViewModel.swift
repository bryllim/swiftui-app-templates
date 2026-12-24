import Foundation
import Observation

/// The next thing on a trip, ready to show.
struct NextThing: Hashable, Sendable {
    var id: TripItem.ID
    var kind: TripItem.Kind
    var title: String
    var time: ClockText
    /// The day, and where it leaves from.
    var detail: String
}

struct CityClock: Hashable, Sendable, Identifiable {
    var city: String
    var time: ClockText
    var day: String
    var id: String { city }
}

/// Something still to do before leaving.
struct Todo: Hashable, Sendable, Identifiable {
    enum Kind: Hashable, Sendable { case booking(TripItem.ID), paper(Paper.ID), bags }
    var kind: Kind
    var title: String
    var detail: String
    var id: Kind { kind }
}

/// One number from a finished trip.
struct Tally: Hashable, Sendable, Identifiable {
    var figure: String
    var caption: String
    var id: String { caption }
}

/// The screen's one large figure and the words that go with it.
struct Headline: Hashable, Sendable {
    var figure: String
    /// Set small beside the figure: am, pm, or nothing.
    var suffix = ""
    var caption: String

    var spoken: String { "\(figure) \(suffix) \(caption)" }
}

struct NowContent: Hashable, Sendable {
    var tripID: Trip.ID
    var title: String
    var phase: TripPhase
    var gyro: GyroState
    var headline: Headline
    var next: NextThing?
    var readiness: Readiness
    var clocks: [CityClock]
    var todos: [Todo]
    /// Set once the trip is over.
    var tallies: [Tally]
    /// `Spent £201.52`, or that nothing has been.
    var spending: String

    init(trip: Trip, now: Date, zone: TimeZone, settings: Settings = Settings()) {
        let wording = Wording(settings)
        tripID = trip.id
        title = trip.name
        let phase = TripPhase(trip, at: now, phone: zone), readiness = Readiness(trip), here = trip.zone(at: now)
        (self.phase, self.readiness) = (phase, readiness)
        let coming = trip.ordered.first { $0.start.date > now }
        next = coming.map { item in
            NextThing(id: item.id, kind: item.kind, title: item.title, time: wording.time(item.start),
                      detail: Wording.relative(item.start.day, to: trip.today(at: now, phone: zone)))
        }
        clocks = []
        todos = []
        tallies = []
        spending = trip.expenses.isEmpty ? "Nothing spent yet" : "\(Wording.money(trip.spent(in: settings.currency))) spent"
        let mood: Mood
        switch phase {
        case .unplanned:
            mood = .idle
            headline = Headline(figure: "0", caption: "things planned")
        case .ahead(let days):
            mood = readiness.isReady ? .aligned : .planning
            headline = Headline(figure: "\(days)", caption: days == 1 ? "day to go" : "days to go")
            todos = Self.todos(trip)
        case .underWay(let day, let total):
            mood = .travelling
            headline = Self.leaving(coming, now: now, wording) ?? Headline(figure: "\(day)", caption: "of \(Wording.plural(total, "day"))")
            clocks = Self.clocks(trip, now: now, here: here, wording)
        case .over(let days):
            mood = .home
            headline = Headline(figure: "\(days)", caption: days == 1 ? "day since you got back" : "days since you got back")
            if days == 0 { headline = Headline(figure: "Home", caption: "since today") }
            tallies = Self.tallies(trip, wording)
        }
        gyro = GyroState(mood: mood, trip: trip, now: now)
    }

    /// When to set off for what comes next, if that is today.
    private static func leaving(_ item: TripItem?, now: Date, _ wording: Wording) -> Headline? {
        guard let item else { return nil }
        let leave = item.start.date.addingTimeInterval(-Double(item.headStart) * 60)
        guard leave > now, leave.timeIntervalSince(now) < 18 * 3_600 else { return nil }
        let time = wording.time(leave, in: item.start.zone)
        return Headline(figure: time.digits, suffix: time.half, caption: "Time to leave, \(Wording.duration(leave.timeIntervalSince(now))) from now")
    }

    private static func clocks(_ trip: Trip, now: Date, here: TimeZone, _ wording: Wording) -> [CityClock] {
        let home = Atlas.place(trip.home), city = trip.city(at: now)
        var list = [CityClock(city: city, time: wording.time(now, in: here), day: Wording.weekday(Day(now, in: here)))]
        if let home, home.city != city {
            list.append(CityClock(city: home.city, time: wording.time(now, in: home.zone), day: Wording.weekday(Day(now, in: home.zone))))
        }
        return list
    }

    private static func tallies(_ trip: Trip, _ wording: Wording) -> [Tally] {
        let journeys = trip.items.filter(\.kind.isTravel)
        let distance = journeys.reduce(0.0) { sum, item in
            guard let from = Atlas.place(item.from), let to = Atlas.place(item.to) else { return sum }
            return sum + GreatCircle(from: from.point, to: to.point).kilometres
        }
        let days = trip.length
        let cities = Set(journeys.compactMap { Atlas.place($0.to)?.city }).subtracting([Atlas.place(trip.home)?.city].compactMap { $0 })
        return [Tally(figure: wording.figure(distance), caption: wording.unit), Tally(figure: "\(days)", caption: days == 1 ? "day" : "days"),
                Tally(figure: "\(cities.count)", caption: cities.count == 1 ? "city" : "cities")]
    }

    private static func todos(_ trip: Trip) -> [Todo] {
        var list = trip.ordered.filter { $0.needsBooking && !$0.isBooked }.map {
            Todo(kind: .booking($0.id), title: "Book \($0.title)", detail: Wording.shortDate($0.start.day))
        }
        list += trip.papers.filter { !$0.isReady }.map { Todo(kind: .paper($0.id), title: $0.title, detail: "Papers") }
        let left = trip.bags.flatMap(\.things).count { !$0.isPacked }
        if left > 0 { list.append(Todo(kind: .bags, title: "Pack \(Wording.plural(left, "more thing"))", detail: Wording.plural(trip.bags.count, "bag"))) }
        return list
    }
}

/// What is next, and am I ready for it.
@MainActor
@Observable
final class NowViewModel: ScreenModel {
    var state = LoadState<NowContent>.loading
    let desk: Desk

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) -> NowContent? {
        desk.trip(in: logbook).map { NowContent(trip: $0, now: desk.time.now, zone: desk.time.zone, settings: logbook.settings) }
    }

    /// Reads the clock again, for as long as the screen is up. On the minute, because that is all it shows.
    func keepTime() async {
        while !Task.isCancelled {
            let second = desk.time.now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            try? await Task.sleep(for: .seconds(60.05 - second))
            if !Task.isCancelled, state.value != nil { await load() }
        }
    }
}
