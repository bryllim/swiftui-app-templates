import Foundation
import Observation

@MainActor
@Observable
final class CheckoutViewModel {
    private(set) var state: LoadState<BagContents> = .loading
    private(set) var machine: CheckoutMachine
    /// What is in the form. Becomes real only when the machine accepts it.
    var address = Address() { didSet { if address != oldValue { recheck() } } }
    /// Problems being shown. A field is not told off until it has been left, or Continue was pressed.
    private(set) var problems: [Address.Field: String] = [:]
    var demoOutcome: DemoPaymentProvider.Outcome = .approve

    /// True when the order that was placed is an earlier try, without what the customer changed after it.
    private(set) var isEarlierTry = false

    /// What was last sent, and the money held for it. Kept until its fate is known.
    private struct Try {
        var bag: Bag
        var address: Address
        var held: PaymentAuthorisation?
    }
    private var last: Try?

    private let repository: any ShopRepository
    private let payment: any PaymentProvider
    private let pricing: Pricing
    private var bag = Bag()
    private var catalogue = Catalogue.empty
    /// Saves run one after another in the order they were asked for.
    private var saving: Task<Void, Never>?
    private let onPlaced: @MainActor (Order) async -> Void

    init(repository: any ShopRepository, payment: any PaymentProvider, pricing: Pricing = .standard, attempt: UUID = UUID(),
         onPlaced: @escaping @MainActor (Order) async -> Void = { _ in }) {
        self.repository = repository
        self.payment = payment
        self.pricing = pricing
        self.onPlaced = onPlaced
        machine = CheckoutMachine(attempt: attempt)
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let (catalogue, bag, known) = try await (repository.catalogue(), repository.bag(), repository.address())
            (self.bag, self.catalogue) = (bag, catalogue)
            let contents = BagContents(bag, catalogue: catalogue, pricing: pricing)
            if let known, address == Address() { address = known }
            state = contents.lines.isEmpty ? .empty : .loaded(contents)
        } catch {
            state = .failed(ShopFault(error))
        }
    }

    // MARK: Address

    func left(_ field: Address.Field) {
        // Leaving a field empty on the way past is not a mistake yet.
        guard !address[field].isEmpty else { return }
        problems[field] = address.problem(with: field)
    }

    /// Clears a complaint the moment it is fixed, and never adds one while typing.
    private func recheck() {
        for field in problems.keys where address.problem(with: field) == nil { problems[field] = nil }
    }

    /// Returns the first field that needs attention, or nil when checkout moved on.
    @discardableResult
    func continueToPayment() -> Address.Field? {
        problems = address.problems
        guard machine.handle(.submitAddress(address)) else { return Address.Field.allCases.first { problems[$0] != nil } }
        return nil
    }

    func changeAddress() { machine.handle(.editAddress) }

    // MARK: Delivery

    /// Changes the sums at once. The bag remembers it too, in case checkout is abandoned here.
    func choose(_ delivery: DeliveryMethod) {
        guard case .address = machine.state, state.value != nil, bag.delivery != delivery else { return }
        bag.delivery = delivery
        state = .loaded(BagContents(bag, catalogue: catalogue, pricing: pricing))
        // The first try may have been placed and have emptied the bag. Saving this would fill it again.
        guard last?.held == nil else { return }
        saving = Task { [saving, repository, bag] in
            await saving?.value
            // The order carries its own copy of the choice, so a failed save costs nothing.
            try? await repository.save(bag)
        }
    }

    func settled() async { await saving?.value }

    // MARK: Paying

    func pay() async {
        guard case .payment(let address) = machine.state, let contents = state.value, machine.handle(.pay) else { return }
        // A bag still being saved would land after the order had emptied it, and fill it again.
        await settled()
        if let demo = payment as? DemoPaymentProvider { await demo.choose(demoOutcome) }

        do {
            if let last, last.bag != bag || last.address != address, let order = try await settle(last) {
                isEarlierTry = true
                return await finish(order)
            }
            if last == nil { last = Try(bag: bag, address: address) }
            let authorisation = try await payment.authorise(contents.totals.total, attempt: machine.attempt)
            last?.held = authorisation
            let draft = OrderDraft(attempt: machine.attempt, bag: bag, address: address, paymentReference: authorisation.reference)
            await finish(try await repository.place(draft))
        } catch {
            let fault = ShopFault(error)
            // The shop said no for certain, so give the money back. If the line merely dropped, the
            // order may exist: keep the hold, and let the next try find out under the same attempt.
            if let held = last?.held, case .soldOut = fault {
                await payment.release(held)
                last?.held = nil
            }
            machine.handle(.fail(fault))
        }
    }

    /// Something changed after a try whose reply never came. Returns that try's order if there is one, because
    /// sending the new details as well could deliver everything twice. If not, clears the way to start again.
    private func settle(_ earlier: Try) async throws -> Order? {
        if let order = try await repository.order(placedBy: machine.attempt) { return order }
        if let held = earlier.held { await payment.release(held) }
        last = nil
        machine.handle(.restart(UUID()))
        return nil
    }

    private func finish(_ order: Order) async {
        machine.handle(.succeed(order))
        await onPlaced(order)
    }
}
