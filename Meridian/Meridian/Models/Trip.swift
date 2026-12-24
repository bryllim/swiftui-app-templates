import Foundation

/// An instant, and the place whose clock it is read on.
struct Moment: Hashable, Codable, Sendable {
    var date: Date
    var zoneID: String

    var zone: TimeZone { TimeZone(identifier: zoneID) ?? .gmt }
    var day: Day { Day(date, in: zone) }
    /// Seconds ahead of Greenwich at this instant, daylight saving included.
    var offset: Int { zone.secondsFromGMT(for: date) }
}

/// One thing on a trip.
struct TripItem: Identifiable, Hashable, Codable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case flight, train, stay, place, reservation

        /// Takes you from one place to another.
        var isTravel: Bool { self == .flight || self == .train }
    }

    let id: UUID
    var kind: Kind
    var title: String
    var start: Moment
    var end: Moment
    /// Where it is, or where it leaves from.
    var from: Place.ID?
    /// Where it arrives, for travel.
    var to: Place.ID?
    var reference: String = ""
    var note: String = ""
    /// Whether this is something to book, and whether that is done.
    var needsBooking = true
    var isBooked = false
    /// How long before the start to set off, in minutes.
    var headStart = 0

    var duration: TimeInterval { end.date.timeIntervalSince(start.date) }
    /// How far the clocks go forward on the way, in seconds. Negative when they go back.
    var clockChange: Int { end.offset - start.offset }

    /// The same item, later or earlier by some minutes.
    func moved(byMinutes minutes: Int) -> TripItem {
        var copy = self
        copy.start.date.addTimeInterval(Double(minutes) * 60)
        copy.end.date.addTimeInterval(Double(minutes) * 60)
        return copy
    }
}

/// A document to have ready before leaving.
struct Paper: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var title: String
    var isReady = false
}

struct Bag: Identifiable, Hashable, Codable, Sendable {
    struct Thing: Identifiable, Hashable, Codable, Sendable {
        let id: UUID
        var name: String
        var count = 1
        var isPacked = false
    }

    let id: UUID
    var name: String
    var things: [Thing] = []
}

struct Expense: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var title: String
    var amount: Money
    var day: Day
}

struct Trip: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var name: String
    /// Where it starts and ends, and the clock that keeps being shown beside the local one.
    var home: Place.ID
    var destination: Place.ID
    /// The dates meant for it. What is planned may begin earlier or end later, and then that counts.
    var leaves: Day?
    var returns: Day?
    var items: [TripItem] = []
    var papers: [Paper] = []
    var bags: [Bag] = []
    var expenses: [Expense] = []

    /// Every item by time. Things that start together keep the longer one first.
    var ordered: [TripItem] {
        items.sorted { ($0.start.date, $1.end.date, $0.id.uuidString) < ($1.start.date, $0.end.date, $1.id.uuidString) }
    }

    /// The first thing planned, or the first minute of the day it is meant to begin if that comes sooner.
    var start: Moment? {
        let first = items.min { $0.start.date < $1.start.date }?.start
        guard let leaves, first.map({ $0.day > leaves }) ?? true else { return first }
        let zone = Atlas.place(home)?.zone ?? .gmt
        return Moment(date: leaves.at(0, in: zone), zoneID: zone.identifier)
    }

    /// The last thing planned to finish, or the last minute of the day it is meant to end if that comes later.
    var end: Moment? {
        let last = items.max { $0.end.date < $1.end.date }?.end
        guard let returns, last.map({ $0.day < returns }) ?? true else { return last }
        let zone = last?.zone ?? Atlas.place(destination)?.zone ?? .gmt
        return Moment(date: (returns + 1).at(0, in: zone).addingTimeInterval(-60), zoneID: zone.identifier)
    }

    /// How many calendar days it touches.
    var length: Int { start.flatMap { start in end.map { max($0.day - start.day + 1, 1) } } ?? 0 }

    /// The clock being kept at an instant: that of the last place reached or left before it.
    func zone(at date: Date) -> TimeZone {
        let travel = ordered.filter(\.kind.isTravel)
        if let last = travel.last(where: { $0.start.date <= date }) {
            return last.end.date <= date ? last.end.zone : last.start.zone
        }
        return travel.first?.start.zone ?? start?.zone ?? Atlas.place(home)?.zone ?? .gmt
    }

    func isUnderWay(at date: Date) -> Bool { (start?.date ?? .distantFuture) <= date && date < (end?.date ?? .distantPast) }

    /// Today's date: the phone's before the trip and after it, and on the way that of the place the traveller is in.
    func today(at now: Date, phone: TimeZone) -> Day { Day(now, in: isUnderWay(at: now) ? zone(at: now) : phone) }

    /// The flight or train that comes next, or the one under way.
    func nextTravel(after date: Date) -> TripItem? {
        ordered.first { $0.kind.isTravel && $0.end.date > date }
    }

    func item(_ id: TripItem.ID) -> TripItem? { items.first { $0.id == id } }
}

/// Everything the app keeps.
struct Logbook: Hashable, Codable, Sendable {
    static let currentVersion = 1

    var version = Logbook.currentVersion
    var trips: [Trip] = []
    var settings = Settings()

    func trip(_ id: Trip.ID) -> Trip? { trips.first { $0.id == id } }

    /// Today's date by the trip under way, or by the phone if none is.
    func today(at now: Date, phone: TimeZone) -> Day { trips.first { $0.isUnderWay(at: now) }?.today(at: now, phone: phone) ?? Day(now, in: phone) }

    /// How long a finished trip stays up before the next one takes its place, unless that one is close.
    static let afterglow = 3 * 86_400.0, close = 14 * 86_400.0

    /// The trip to open on: the one under way, else one just finished, else the next to start, else the last to end.
    func current(at now: Date) -> Trip? {
        let dated = trips.filter { $0.start != nil }
        let ahead = dated.filter { ($0.end?.date ?? .distantPast) > now }.min { ($0.start?.date ?? .distantFuture) < ($1.start?.date ?? .distantFuture) }
        let ended = dated.filter { ($0.end?.date ?? .distantFuture) <= now }.max { ($0.end?.date ?? .distantPast) < ($1.end?.date ?? .distantPast) }
        if let ended, let end = ended.end?.date, now.timeIntervalSince(end) < Self.afterglow,
           (ahead?.start?.date ?? .distantFuture).timeIntervalSince(now) > Self.close { return ended }
        return ahead ?? ended ?? trips.first
    }
}

struct Settings: Hashable, Codable, Sendable {
    enum Appearance: String, Codable, CaseIterable, Sendable { case system, light, dark }
    enum Clock: String, Codable, CaseIterable, Sendable { case system, twelve, twentyFour }
    enum Units: String, Codable, CaseIterable, Sendable { case kilometres, miles }

    var appearance = Appearance.system
    var clock = Clock.system
    var units = Units.kilometres
    /// What spending is added up in.
    var currency = "GBP"
    var hapticsEnabled = true
}
