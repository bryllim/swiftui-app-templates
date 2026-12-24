import Foundation

/// Roughly how warm a place is at a time of year, from its latitude and the month alone. It is only for
/// choosing what to suggest: no forecast is involved, and the app says so.
enum Climate: Int, Comparable, Sendable {
    case cold, cool, warm, hot

    static func < (a: Climate, b: Climate) -> Bool { a.rawValue < b.rawValue }

    init(latitude: Double, month: Int) {
        let mean = 27 - 0.0075 * latitude * latitude, swing = 0.3 * abs(latitude)
        // The warmest weeks trail midsummer by about one.
        let warmest = latitude >= 0 ? 7.5 : 1.5
        let degrees = mean + swing * cos(2 * .pi * (Double(month) + 0.5 - warmest) / 12)
        self = degrees < 10 ? .cold : (degrees < 18 ? .cool : (degrees < 26 ? .warm : .hot))
    }
}

/// What to take, worked out from how long the trip is, how warm it should be and how far it goes.
enum Packing {
    struct Suggestion: Hashable, Sendable, Identifiable {
        var name: String
        var count = 1
        var id: String { name }
    }

    static func climate(of trip: Trip) -> Climate? {
        guard let place = Atlas.place(trip.destination), let start = trip.start else { return nil }
        return Climate(latitude: place.point.latitude, month: start.day.civil.month)
    }

    /// Everything worth suggesting, less what is already in a bag.
    static func suggestions(for trip: Trip) -> [Suggestion] {
        let days = trip.length
        guard days > 0 else { return [] }
        var list = [Suggestion(name: "T-shirts", count: min(days, 7)), Suggestion(name: "Underwear", count: min(days + 1, 8)), Suggestion(name: "Socks", count: min(days + 1, 8))]
        if days > 1 { list.append(Suggestion(name: "Nightclothes")) }
        switch climate(of: trip) {
        case .cold: list += [Suggestion(name: "Jumpers", count: 2), Suggestion(name: "Down jacket"), Suggestion(name: "Gloves and hat"), Suggestion(name: "Warm socks", count: 2)]
        case .cool: list += [Suggestion(name: "Jumpers", count: 2), Suggestion(name: "Rain jacket")]
        case .warm: list += [Suggestion(name: "Light jacket"), Suggestion(name: "Sunglasses"), Suggestion(name: "Sunscreen")]
        case .hot: list += [Suggestion(name: "Sun hat"), Suggestion(name: "Sunglasses"), Suggestion(name: "Sunscreen"), Suggestion(name: "Swimming things")]
        case nil: break
        }
        if trip.items.contains(where: { $0.kind == .flight && $0.duration > 6 * 3_600 }) { list += [Suggestion(name: "Eye mask"), Suggestion(name: "Neck pillow")] }
        list += [Suggestion(name: "Toothbrush"), Suggestion(name: "Medicine"), Suggestion(name: "Charger")]
        if Atlas.place(trip.home)?.country != Atlas.place(trip.destination)?.country { list.append(Suggestion(name: "Plug adapter")) }
        if days > 8 { list.append(Suggestion(name: "Laundry bag")) }
        let taken = trip.bags.flatMap(\.things).map { $0.name.lowercased() }
        // “Charger and adapter” covers both a charger and an adapter.
        return list.filter { wanted in !taken.contains { covers($0, wanted.name.lowercased()) } }
    }

    private static func covers(_ name: String, _ wanted: String) -> Bool {
        name.contains(wanted) || wanted.split(separator: " ").last.map { $0.count > 5 && name.contains($0) } == true
    }
}
