import Foundation

/// Checkout as a state machine. Views can only ask; this decides whether the ask makes sense now.
///
/// Two things stop an order being placed twice. `pay` is accepted only from `.payment`, so a second
/// tap while the first is in flight does nothing. And `attempt` stays the same from one try to the next, so if a
/// reply is lost and the customer tries again, the shop recognises the attempt and returns the first order.
/// It is replaced only by `restart`, once the shop has said that nothing was ordered under the old one.
struct CheckoutMachine: Sendable, Hashable {
    enum State: Sendable, Hashable {
        case address
        case payment(Address)
        case placing(Address)
        case placed(Order)
    }

    enum Event: Sendable, Hashable {
        case submitAddress(Address)
        case editAddress
        case pay
        /// What is being ordered has changed since the last try, and the last try came to nothing.
        case restart(UUID)
        case succeed(Order)
        case fail(ShopFault)
    }

    private(set) var attempt: UUID
    private(set) var state: State = .address
    /// Why the last payment did not go through. Cleared by the next move.
    private(set) var fault: ShopFault?

    init(attempt: UUID = UUID()) { self.attempt = attempt }

    /// Returns false, and changes nothing, when the event does not belong to the current state.
    @discardableResult
    mutating func handle(_ event: Event) -> Bool {
        switch (state, event) {
        case (.address, .submitAddress(let address)):
            guard address.problems.isEmpty else { return false }
            state = .payment(address.tidied)
            fault = nil
        case (.payment, .editAddress):
            state = .address
            fault = nil
        case (.payment(let address), .pay):
            state = .placing(address)
            fault = nil
        case (.placing, .restart(let attempt)):
            self.attempt = attempt
        case (.placing, .succeed(let order)):
            state = .placed(order)
        case (.placing(let address), .fail(let reason)):
            state = .payment(address)
            fault = reason
        default:
            return false
        }
        return true
    }

    var order: Order? {
        if case .placed(let order) = state { order } else { nil }
    }

    var isPlacing: Bool {
        if case .placing = state { true } else { false }
    }
}
