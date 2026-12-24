import Foundation

/// Three trips placed around today: one soon, one a few months gone, one far off. The hotels, restaurants
/// and reference numbers are invented. The cities, distances and time zones are real.
enum SampleTrips {
    /// How soon the first trip starts, in days.
    static let daysAhead = 12

    static let japanID = id(1), lisbonID = id(2), patagoniaID = id(3)
    /// One of each kind of thing, for previews and launch arguments.
    static let flightID = id(101), trainID = id(102), stayID = id(103), unbookedID = id(106), placeID = id(108), bagID = id(1_200), thingID = id(1_201), expenseID = id(1_600)

    static func make(today: Day) -> Logbook {
        Logbook(trips: [japan(from: today + daysAhead), lisbon(from: today - 96), patagonia(from: today + 292)])
    }

    /// The same number always gives the same identifier, so samples can be found again.
    static func id(_ number: Int) -> UUID {
        UUID(uuidString: String(format: "4D455249-4449-414E-8000-%012d", number)) ?? UUID()
    }

    /// Writes one trip's items in the clock of the place each happens in.
    struct Writer {
        let first: Day
        var next: Int
        var items: [TripItem] = []

        func moment(_ day: Int, _ hour: Int, _ minute: Int, _ place: Place.ID) -> Moment {
            let zone = Atlas.place(place)?.zone ?? .gmt
            return Moment(date: (first + day).at(hour, minute, in: zone), zoneID: zone.identifier)
        }

        mutating func travel(_ kind: TripItem.Kind, _ title: String, _ from: Place.ID, _ to: Place.ID, _ day: Int, _ leave: (Int, Int),
                             takes minutes: Int, ref: String = "", note: String = "", booked: Bool = true, needsBooking: Bool = true, headStart: Int) {
            let start = moment(day, leave.0, leave.1, from)
            let end = Moment(date: start.date.addingTimeInterval(Double(minutes) * 60), zoneID: Atlas.place(to)?.zoneID ?? start.zoneID)
            append(TripItem(id: SampleTrips.id(next), kind: kind, title: title, start: start, end: end, from: from, to: to, reference: ref, note: note,
                            needsBooking: needsBooking, isBooked: booked && needsBooking, headStart: headStart))
        }

        mutating func stay(_ title: String, _ place: Place.ID, _ day: Int, nights: Int, ref: String = "", out: Int = 11, booked: Bool = true) {
            append(TripItem(id: SampleTrips.id(next), kind: .stay, title: title, start: moment(day, 15, 0, place), end: moment(day + nights, out, 0, place),
                            from: place, reference: ref, isBooked: booked))
        }

        mutating func visit(_ kind: TripItem.Kind = .place, _ title: String, _ place: Place.ID, _ day: Int, _ from: (Int, Int), _ to: (Int, Int),
                            ref: String = "", note: String = "", booked: Bool = false, headStart: Int = 30) {
            append(TripItem(id: SampleTrips.id(next), kind: kind, title: title, start: moment(day, from.0, from.1, place), end: moment(day, to.0, to.1, place),
                            from: place, reference: ref, note: note, needsBooking: kind == .reservation, isBooked: booked, headStart: headStart))
        }

        private mutating func append(_ item: TripItem) {
            items.append(item)
            next += 1
        }
    }

    private static func japan(from day: Day) -> Trip {
        var w = Writer(first: day, next: 100)
        w.travel(.train, "Train to Heathrow", "london", "LHR", 0, (6, 52), takes: 38, needsBooking: false, headStart: 35)
        w.travel(.flight, "Flight to Tokyo", "LHR", "HND", 0, (9, 35), takes: 825, ref: "KX4T9P", note: "Seat 31A, window. Terminal 3.", headStart: 150)
        w.travel(.train, "Train to Asakusa", "HND", "tokyo", 1, (9, 30), takes: 42, needsBooking: false, headStart: 10)
        w.stay("Kanda Yado", "tokyo", 1, nights: 3, ref: "88213", out: 10)
        w.visit(.reservation, "Soba counter, Yanaka", "tokyo", 1, (19, 0), (20, 30), booked: true)
        w.visit(.place, "Garden and museum, Nezu", "tokyo", 2, (10, 0), (12, 30))
        w.visit(.reservation, "Listening bar, Shibuya", "tokyo", 2, (20, 0), (22, 0), booked: false)
        w.travel(.train, "Train to Nikkō", "tokyo", "nikko", 3, (7, 30), takes: 110, ref: "N-0417", headStart: 25)
        w.visit(.place, "Shrines and the cedar road", "nikko", 3, (9, 40), (14, 0))
        w.travel(.train, "Back to Tokyo", "nikko", "tokyo", 3, (15, 5), takes: 114, ref: "N-0418", headStart: 20)
        w.travel(.train, "Train to Kyoto", "tokyo", "kyoto", 4, (11, 33), takes: 132, ref: "E 6C, 6D", note: "Sit on the right for Mount Fuji.", headStart: 30)
        w.stay("Shirakawa Machiya", "kyoto", 4, nights: 3, ref: "MC-1902")
        w.visit(.place, "Fushimi Inari, before the crowds", "kyoto", 5, (6, 45), (9, 15))
        w.visit(.reservation, "Tea in Uji", "kyoto", 5, (14, 0), (15, 30), booked: true)
        w.visit(.reservation, "Tasting menu, Gion", "kyoto", 5, (18, 30), (21, 0), ref: "Table for 2", booked: true)
        w.visit(.place, "Arashiyama on foot", "kyoto", 6, (9, 0), (13, 0))
        w.travel(.train, "Train to Kansai airport", "kyoto", "KIX", 7, (11, 30), takes: 78, headStart: 30)
        w.travel(.flight, "Flight to Seoul", "KIX", "ICN", 7, (15, 20), takes: 115, ref: "KX4T9P", headStart: 120)
        w.travel(.flight, "Flight to London", "ICN", "LHR", 7, (18, 20), takes: 865, ref: "KX4T9P", headStart: 0)
        var trip = Trip(id: japanID, name: "Japan", home: "london", destination: "tokyo", items: w.items)
        trip.papers = papers(1_000, [("Passport", true), ("Entry form", true), ("Travel insurance", true), ("Rail pass voucher", false)])
        trip.bags = [
            bag(1_100, "Carry-on", [("Passport and cards", 1, true), ("Charger and adapter", 1, true), ("Headphones", 1, true), ("Book", 1, false), ("Eye mask", 1, false), ("Warm socks", 1, false)]),
            bag(1_200, "Suitcase", [("T-shirts", 5, true), ("Jumpers", 2, true), ("Trousers", 2, true), ("Underwear", 8, false), ("Down jacket", 1, false),
                                    ("Walking shoes", 1, true), ("Gloves and hat", 1, false), ("Umbrella", 1, false)]),
            bag(1_300, "Wash bag", [("Toothbrush", 1, false), ("Sunscreen", 1, false), ("Plasters", 1, true), ("Medicine", 1, false)])
        ]
        return trip
    }

    private static func lisbon(from day: Day) -> Trip {
        var w = Writer(first: day, next: 300)
        w.travel(.flight, "Flight to Lisbon", "LGW", "LIS", 0, (11, 10), takes: 165, ref: "R7PLQ2", headStart: 150)
        w.stay("Casa do Largo", "lisbon", 0, nights: 4, ref: "5520")
        w.visit(.reservation, "Fado, Alfama", "lisbon", 1, (20, 30), (22, 30), booked: true)
        w.travel(.train, "Train to Sintra", "lisbon", "sintra", 2, (9, 11), takes: 40, needsBooking: false, headStart: 15)
        w.visit(.place, "Palaces and the wall walk", "sintra", 2, (10, 0), (15, 0))
        w.travel(.train, "Back to Lisbon", "sintra", "lisbon", 2, (16, 20), takes: 40, needsBooking: false, headStart: 15)
        w.travel(.flight, "Flight to London", "LIS", "LGW", 4, (17, 45), takes: 160, ref: "R7PLQ2", headStart: 120)
        var trip = Trip(id: lisbonID, name: "Lisbon", home: "london", destination: "lisbon", items: w.items)
        trip.papers = papers(1_400, [("Passport", true), ("Health card", true)])
        trip.bags = [bag(1_500, "Backpack", [("Shirts", 4, true), ("Swimming things", 1, true), ("Charger", 1, true), ("Sunglasses", 1, true)])]
        trip.expenses = [("Dinner, Alfama", 6_840, 0), ("Tram and metro", 1_320, 1), ("Fado tickets", 5_000, 1), ("Palace entry", 2_800, 2), ("Lunch in Sintra", 3_450, 2), ("Tiles", 4_200, 3)]
            .enumerated().map { Expense(id: id(1_600 + $0.offset), title: $0.element.0, amount: Money(minorUnits: $0.element.1, currency: "EUR"), day: day + $0.element.2) }
        return trip
    }

    private static func patagonia(from day: Day) -> Trip {
        var w = Writer(first: day, next: 500)
        w.travel(.flight, "Flight to Santiago", "LHR", "SCL", 0, (21, 55), takes: 875, ref: "TT81ZC", headStart: 150)
        w.travel(.flight, "Flight to Punta Arenas", "SCL", "PUQ", 1, (13, 40), takes: 205, booked: false, headStart: 0)
        w.stay("Cabin by the sound", "puertonatales", 2, nights: 6, booked: false)
        var trip = Trip(id: patagoniaID, name: "Patagonia", home: "london", destination: "puertonatales", items: w.items)
        trip.papers = papers(1_700, [("Passport", true), ("Park permits", false), ("Travel insurance", false)])
        trip.bags = [bag(1_800, "Rucksack", [("Boots", 1, false), ("Shell jacket", 1, false), ("Sleeping bag", 1, false)])]
        return trip
    }

    private static func papers(_ first: Int, _ list: [(String, Bool)]) -> [Paper] {
        list.enumerated().map { Paper(id: id(first + $0.offset), title: $0.element.0, isReady: $0.element.1) }
    }

    private static func bag(_ first: Int, _ name: String, _ list: [(String, Int, Bool)]) -> Bag {
        Bag(id: id(first), name: name, things: list.enumerated().map { Bag.Thing(id: id(first + 1 + $0.offset), name: $0.element.0, count: $0.element.1, isPacked: $0.element.2) })
    }
}
