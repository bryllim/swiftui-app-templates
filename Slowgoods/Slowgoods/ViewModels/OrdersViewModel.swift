import Foundation
import Observation

@MainActor
@Observable
final class OrdersViewModel {
    struct Row: Sendable, Hashable, Identifiable {
        var order: Order
        var journey: OrderJourney
        var stage: OrderJourney.Stage
        var progress: Double
        var id: UUID { order.id }
        var isActive: Bool { stage != .arrived }

        init(_ order: Order, at date: Date, calendar: Calendar) {
            self.order = order
            journey = OrderJourney(placedAt: order.placedAt, method: order.delivery, calendar: calendar)
            (stage, progress) = (journey.stage(at: date), journey.progress(at: date))
        }
    }

    struct Orders: Sendable, Hashable {
        var active: [Row]
        var past: [Row]

        init(_ rows: [Row]) { (active, past) = (rows.filter(\.isActive), rows.filter { !$0.isActive }) }
    }

    private(set) var state: LoadState<Orders> = .loading
    private let repository: any ShopRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(repository: any ShopRepository, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }) {
        self.repository = repository
        self.calendar = calendar
        self.now = now
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let date = now(), rows = try await repository.orders().map { Row($0, at: date, calendar: calendar) }
            state = rows.isEmpty ? .empty : .loaded(Orders(rows))
        } catch {
            state = .failed(ShopFault(error))
        }
    }
}

/// One order and its route. Dragging along the route looks at another moment without changing anything.
@MainActor
@Observable
final class OrderViewModel {
    private(set) var state: LoadState<OrdersViewModel.Row> = .loading
    /// Where the marker is being held, 0...1. Nil when it is left where the order really is.
    private(set) var scrub: Double?
    let orderID: UUID?

    private let repository: any ShopRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// Passing nil opens the newest order.
    init(orderID: UUID?, repository: any ShopRepository, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }) {
        self.orderID = orderID
        self.repository = repository
        self.calendar = calendar
        self.now = now
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let orders = try await repository.orders()
            guard let order = orderID == nil ? orders.first : orders.first(where: { $0.id == orderID }) else {
                state = .empty
                return
            }
            state = .loaded(.init(order, at: now(), calendar: calendar))
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    /// Returns true when the drag has just crossed a stop, which is worth a tick.
    func look(at position: Double) -> Bool {
        let place = min(max(position, 0), 1)
        let before = scrub.map(stage) ?? state.value?.stage
        scrub = place
        return stage(place) != before
    }

    func letGo() { scrub = nil }

    private func stage(_ position: Double) -> OrderJourney.Stage {
        OrderJourney.Stage.allCases.last { $0.position <= position + 0.0001 } ?? .placed
    }

    /// The moment being looked at.
    var shown: (stage: OrderJourney.Stage, date: Date, position: Double, isFuture: Bool)? {
        guard let row = state.value else { return nil }
        guard let scrub else { return (row.stage, now(), row.progress, false) }
        return (stage(scrub), row.journey.date(at: scrub), scrub, scrub > row.progress)
    }
}
