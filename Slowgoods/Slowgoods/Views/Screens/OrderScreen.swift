import SwiftUI

/// One order: the ball as far along its route as the parcel is, when each stop is, and what is in it.
struct OrderScreen: View {
    let model: OrderViewModel
    let close: () -> Void
    /// How far the ball has rolled since the screen opened.
    @State private var rolled = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var headline = 128.0
    @Environment(\.motion) private var motion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading:
                    if let row = StandIn.orders.active.first ?? StandIn.orders.past.first { journey(row, shown: (row.stage, Date(), 0, false)).standIn("Loading this order") }
                case .empty:
                    StatePanel(mood: .empty, title: "Order not found", message: "It may have been placed on another phone.", actionTitle: "Back to orders", action: close)
                case .failed(let fault):
                    StatePanel(fault: fault, about: "this order") { Task { await model.load() } }
                case .loaded(let row):
                    if let shown = model.shown { journey(row, shown: shown) }
                }
            }
            .padding(.top, 44)
        }
        .scrollIndicators(.hidden)
        .background(.ground)
        .overlay(alignment: .top) { header }
        .swipeBack(close)
        .task { await load() }
    }

    private func load() async {
        await model.load()
        withAnimation(motion(Motion.roll)) { rolled = model.state.value?.progress ?? 0 }
    }

    private var header: some View {
        HStack {
            IconButton(.back, label: "Back to orders", action: close).padding(.leading, -12)
            Spacer()
            if let row = model.state.value {
                ShareLink(item: summary(row)) {
                    IconView(.share, size: 20).foregroundStyle(.type).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel("Share this order")
                .padding(.trailing, -12)
            }
        }
        .padding(.horizontal, 20)
        .background { PageFade(edge: .top, depth: 20).padding(.bottom, -20).ignoresSafeArea(edges: .top) }
    }

    private func summary(_ row: OrdersViewModel.Row) -> String {
        "\(row.order.title), \(row.order.summary). \(row.journey.headline(for: row.stage)), \(row.journey.method == .collect ? "ready" : "due") \(row.journey.arrival.dayText)."
    }

    private typealias Moment = (stage: OrderJourney.Stage, date: Date, position: Double, isFuture: Bool)

    private func journey(_ row: OrdersViewModel.Row, shown: Moment) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                DisplayText(row.journey.headline(for: shown.stage), style: .display)
                    .id(shown.stage)
                    .transition(motion.isReduced ? .opacity : .blurFade)
            }
            // Room for two lines whichever stage is showing, so the ball does not move under the finger.
            .frame(maxWidth: .infinity, minHeight: min(headline, 154), alignment: .bottomLeading)
            .animation(motion(Motion.nudge), value: shown.stage)
            .foregroundStyle(.type)
            .padding(.horizontal, 20)
            .padding(.top, 20)
            RouteLine(progress: model.scrub ?? rolled, name: row.journey.name(of: shown.stage), ball: 76, margin: 20, note: moment(shown, row)) { place in
                if model.look(at: place) { Haptics.tick() }
            } letGo: {
                withAnimation(motion(Motion.settle)) {
                    rolled = row.progress
                    model.letGo()
                }
            }
            .padding(.top, 40)
            .padding(.bottom, 52)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(row.journey.stops) { stop in
                    Hairline()
                    LedgerRow(label: row.journey.name(of: stop.stage), value: stop.date.momentText, tone: stop.stage <= row.stage ? .type : .typeSoft)
                        .padding(.vertical, 13)
                        .accessibilityValue(stop.stage <= row.stage ? "Done" : "Expected")
                }
                contents(row.order)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
    }

    private func moment(_ shown: Moment, _ row: OrdersViewModel.Row) -> String {
        guard model.scrub == nil else { return shown.isFuture ? "Expected \(shown.date.momentText)" : shown.date.momentText }
        if row.stage == .arrived { return row.journey.arrival.momentText }
        return "\(row.journey.method == .collect ? "Ready" : "Due") \(row.journey.arrival.momentText)"
    }

    private func contents(_ order: Order) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline().padding(.bottom, 32)
            ForEach(order.lines) { line in
                ItemRow(form: line.form, colours: line.colours, title: line.quantity > 1 ? "\(line.quantity) × \(line.name)" : line.name,
                        detail: line.variantName, price: line.price * line.quantity)
            }
            TotalsLedger(totals: order.totals, delivery: order.delivery).padding(.top, 24)
            Text("\(order.address.name)\n\(order.address.street)\n\(order.address.postcode) \(order.address.town)")
                .type(.label)
                .padding(.top, 32)
            Text("\(order.title), placed \(order.placedAt.momentText). Payment reference \(order.paymentReference).")
                .type(.label)
                .foregroundStyle(.typeSoft)
                .padding(.top, 12)
        }
        .foregroundStyle(.type)
    }
}

#Preview("Loaded") { OrderScreen(model: OrderViewModel(orderID: nil, repository: PreviewShop.repository())) {} }
#Preview("Loading") { OrderScreen(model: OrderViewModel(orderID: nil, repository: PreviewShop.repository(PreviewShop.loading))) {} }
#Preview("Empty") { OrderScreen(model: OrderViewModel(orderID: nil, repository: PreviewShop.repository(PreviewShop.empty))) {} }
#Preview("Error") { OrderScreen(model: OrderViewModel(orderID: nil, repository: PreviewShop.repository(PreviewShop.failed))) {} }
