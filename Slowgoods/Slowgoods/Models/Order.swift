import Foundation

/// What is sent to the shop when someone pays.
struct OrderDraft: Sendable, Hashable {
    /// The same for every try at the same order. The shop files at most one order under it.
    var attempt: UUID
    var bag: Bag
    var address: Address
    var paymentReference: String
}

/// A placed order. Names and prices are copied in, because the catalogue will move on.
struct Order: Identifiable, Codable, Sendable, Hashable {
    struct Line: Codable, Sendable, Hashable, Identifiable {
        var key: ItemKey
        var name: String
        var variantName: String
        var form: ObjectForm
        var colours: Colourway
        var price: Money
        var quantity: Int

        var id: String { key.id }
    }

    let id: UUID
    var number: Int
    var placedAt: Date
    var lines: [Line]
    var totals: Pricing.Totals
    var delivery: DeliveryMethod
    var address: Address
    var paymentReference: String

    var title: String { "Order \(number)" }
    var count: Int { lines.reduce(0) { $0 + $1.quantity } }

    /// "Morning mug and 2 more".
    var summary: String {
        guard let first = lines.first else { return "Nothing" }
        let others = count - first.quantity
        let lead = first.quantity > 1 ? "\(first.quantity) × \(first.name)" : first.name
        return others > 0 ? "\(lead) and \(others) more" : lead
    }
}

/// Where an order is, worked out from when it was placed and how it travels.
/// A real shop would send these moments from its carrier. The shape of the data is the same.
struct OrderJourney: Sendable, Hashable {
    enum Stage: Int, Sendable, CaseIterable, Comparable {
        case placed, packed, onTheWay, nearby, arrived
        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }

        /// How far along the route each stop sits.
        var position: Double {
            switch self {
            case .placed: 0
            case .packed: 0.22
            case .onTheWay: 0.44
            case .nearby: 0.78
            case .arrived: 1
            }
        }
    }

    struct Stop: Sendable, Hashable, Identifiable {
        var stage: Stage
        var date: Date
        var id: Int { stage.rawValue }
    }

    let stops: [Stop]
    let method: DeliveryMethod

    init(placedAt: Date, method: DeliveryMethod, calendar: Calendar = .current) {
        self.method = method
        let due = WorkingDays.adding(method.workingDays.upperBound, to: placedAt, calendar: calendar)
        func at(_ hour: Int, _ day: Date) -> Date { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day }
        func after(_ days: Int) -> Date { WorkingDays.adding(days, to: placedAt, calendar: calendar) }

        let dates: [Date] = switch method {
        case .standard: [placedAt, at(11, after(1)), at(16, after(1)), at(9, due), at(15, due)]
        case .express: [placedAt, at(9, after(1)), at(11, after(1)), at(9, due), at(13, due)]
        case .collect: [placedAt, at(9, due), at(10, due), at(11, due), at(12, due)]
        }
        stops = zip(Stage.allCases, dates).map { Stop(stage: $0, date: $1) }
    }

    func stage(at now: Date) -> Stage { stops.last { $0.date <= now }?.stage ?? .placed }

    var arrival: Date { stops.last?.date ?? .distantFuture }

    /// 0 at the shop, 1 at the door, moving steadily between stops.
    func progress(at now: Date) -> Double {
        for (a, b) in zip(stops, stops.dropFirst()) where now < b.date {
            let span = b.date.timeIntervalSince(a.date)
            let t = span > 0 ? min(max(now.timeIntervalSince(a.date) / span, 0), 1) : 1
            return a.stage.position + (b.stage.position - a.stage.position) * t
        }
        return 1
    }

    /// The moment the order was, or will be, at a point on the route. The reverse of `progress`.
    func date(at progress: Double) -> Date {
        for (a, b) in zip(stops, stops.dropFirst()) where progress <= b.stage.position {
            let t = (progress - a.stage.position) / (b.stage.position - a.stage.position)
            return a.date.addingTimeInterval(b.date.timeIntervalSince(a.date) * min(max(t, 0), 1))
        }
        return arrival
    }
}
