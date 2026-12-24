import Foundation

struct PaymentAuthorisation: Sendable, Hashable {
    var reference: String
}

/// The seam for Apple Pay or a payment company. Nothing in the app ever sees a card number:
/// a real provider presents its own sheet and hands back a reference.
protocol PaymentProvider: Sendable {
    /// Holds the money. Must be idempotent for a given `attempt`: asked twice, it charges once.
    func authorise(_ amount: Money, attempt: UUID) async throws -> PaymentAuthorisation
    /// Lets the money go again, when the shop could not fill the order after all.
    func release(_ authorisation: PaymentAuthorisation) async
}

/// Moves no money. Approves, or declines, as the customer chooses on the demo payment step.
actor DemoPaymentProvider: PaymentProvider {
    enum Outcome: String, CaseIterable, Sendable, Identifiable {
        case approve, decline
        var id: String { rawValue }
    }

    private(set) var outcome: Outcome = .approve
    private let pause: Duration
    private var approved: [UUID: PaymentAuthorisation] = [:]
    private(set) var released: [PaymentAuthorisation] = []

    init(pause: Duration = .milliseconds(900)) { self.pause = pause }

    func choose(_ outcome: Outcome) { self.outcome = outcome }

    func authorise(_ amount: Money, attempt: UUID) async throws -> PaymentAuthorisation {
        if let earlier = approved[attempt] { return earlier }
        try await Task.sleep(for: pause)
        guard outcome == .approve else { throw ShopFault.paymentDeclined }
        let authorisation = PaymentAuthorisation(reference: "DEMO-" + attempt.uuidString.prefix(8))
        approved[attempt] = authorisation
        return authorisation
    }

    func release(_ authorisation: PaymentAuthorisation) {
        released.append(authorisation)
        approved = approved.filter { $0.value != authorisation }
    }
}
