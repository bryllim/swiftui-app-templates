import SwiftUI

/// Orders on their way, each said in large type over its route, then a plain list of the ones that have arrived.
struct OrdersScreen: View {
    let model: OrdersViewModel
    let open: (UUID) -> Void
    let browse: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading:
                    contents(StandIn.orders).standIn("Loading your orders")
                case .empty:
                    StatePanel(mood: .empty, title: "No orders yet", message: "When you place an order you can follow it here.", actionTitle: "Go to the shop", action: browse)
                case .failed(let fault):
                    StatePanel(fault: fault, about: "your orders") { Task { await model.load() } }
                case .loaded(let orders):
                    // With something on its way, where it is matters more than what the page is called.
                    if orders.active.isEmpty { ScreenTitle(title: "Orders") }
                    contents(orders)
                }
            }
        }
        .scrollIndicators(.hidden)
        .background(.ground)
        .task { await model.load() }
    }

    private func contents(_ orders: OrdersViewModel.Orders) -> some View {
        VStack(spacing: 0) {
            ForEach(orders.active) { row in button(row) { ActiveOrder(row: row) } }
            ForEach(orders.past) { row in
                Hairline()
                button(row) { PastOrder(row: row) }
            }
            Hairline()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
    }

    private func button<Label: View>(_ row: OrdersViewModel.Row, @ViewBuilder label: () -> Label) -> some View {
        Button { open(row.id) } label: {
            label().contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.order.title). \(row.journey.headline(for: row.stage)). \(row.order.summary). \(row.isActive ? "Due" : "Arrived") \(row.journey.arrival.dayText)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ActiveOrder: View {
    let row: OrdersViewModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DisplayText(row.journey.headline(for: row.stage), style: .word).foregroundStyle(.type)
            Text("\(row.order.summary). \(row.journey.method == .collect ? "Ready" : "Due") \(row.journey.arrival.dayText)")
                .type(.label)
                .foregroundStyle(.typeSoft)
                .multilineTextAlignment(.leading)
                .padding(.top, 8)
            RouteLine(progress: row.progress, name: row.journey.name(of: row.stage), ball: 44).padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 22)
        .padding(.bottom, 56)
    }
}

private struct PastOrder: View {
    let row: OrdersViewModel.Row

    var body: some View {
        if let first = row.order.lines.first {
            ItemRow(form: first.form, colours: first.colours, title: row.order.summary,
                    detail: "\(row.journey.name(of: .arrived)) \(row.journey.arrival.dayText)", price: row.order.totals.total)
                .padding(.vertical, 4)
        }
    }
}

#Preview("Loaded") { OrdersScreen(model: OrdersViewModel(repository: PreviewShop.repository()), open: { _ in }, browse: {}) }
#Preview("Loading") { OrdersScreen(model: OrdersViewModel(repository: PreviewShop.repository(PreviewShop.loading)), open: { _ in }, browse: {}) }
#Preview("Empty") { OrdersScreen(model: OrdersViewModel(repository: PreviewShop.repository(PreviewShop.empty)), open: { _ in }, browse: {}) }
#Preview("Error") { OrdersScreen(model: OrdersViewModel(repository: PreviewShop.repository(PreviewShop.failed)), open: { _ in }, browse: {}) }
