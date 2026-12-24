import SwiftUI

/// Stacks the app: tabs, then the words that switch them, then full pages, then whatever is on its way to the bag.
struct RootView: View {
    @State var app: AppModel
    @State private var visited: Set<ShopTab> = []
    @Environment(\.motion) private var motion

    var body: some View {
        ZStack {
            tabs
                .environment(\.openItem, app.product?.route.key)
                .hiddenFromVoiceOver(isCovered)
            if let product = app.product {
                ProductScreen(model: product.model, source: product.route.source, bagCount: app.bagCount, isCounting: app.bag.state.isLoading, fly: fly, openBag: openBag, close: app.closeProduct)
                    .id(product.route.id)
            }
            if let order = app.order {
                OrderScreen(model: order.model) { withAnimation(motion(Motion.settle)) { app.closeOrder() } }
                    .id(order.route.id)
                    .transition(page)
            }
            if let checkout = app.checkout {
                CheckoutScreen(model: checkout, close: closeCheckout) { placed in
                    app.tab = .orders
                    withAnimation(motion(Motion.settle)) {
                        app.closeCheckout()
                        app.follow(placed.id)
                    }
                }
                .transition(page)
            }
            ForEach(app.flights) { flight in
                FlightView(flight: flight) { land(flight) }
            }
        }
        .animation(motion(Motion.settle), value: app.checkout == nil)
        .overlay(alignment: .bottom) { notes }
        .task { await app.start() }
        .onChange(of: app.tab, initial: true) { _, tab in visited.insert(tab) }
    }

    private var isCovered: Bool { app.product != nil || app.order != nil || app.checkout != nil }
    private var page: AnyTransition { motion.isReduced ? .opacity : .move(edge: .bottom) }

    // MARK: Tabs

    private var tabs: some View {
        ZStack {
            Rectangle().fill(.ground).ignoresSafeArea()
            ForEach(ShopTab.allCases.filter { visited.contains($0) || $0 == app.tab }, id: \.self) { tab in
                // Tabs already visited stay alive, so each keeps its scroll position.
                screen(tab)
                    .opacity(tab == app.tab ? 1 : 0)
                    .allowsHitTesting(tab == app.tab)
                    .hiddenFromVoiceOver(tab != app.tab)
            }
        }
        // Pages scroll behind the clock without showing through it. The shop looks after its own.
        .overlay(alignment: .top) { ClockCover().opacity(app.tab == .shop ? 0 : 1) }
        // Room for the words, which are laid over the top rather than put here: the bag has a text
        // field, and a bar that was part of this inset would ride up on the keyboard.
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: WordBar.height) }
        .ignoresSafeArea(.keyboard, edges: app.tab == .bag ? [] : .bottom)
        .overlay(alignment: .bottom) {
            WordBar(selection: Binding { app.tab } set: { select($0) }, bagCount: app.bagCount, isCounting: app.bag.state.isLoading, fades: app.tab != .bag)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
    }

    @ViewBuilder private func screen(_ tab: ShopTab) -> some View {
        switch tab {
        case .shop: ShopScreen(model: app.shop, open: app.open)
        case .search: SearchScreen(model: app.search, open: app.open)
        case .saved: SavedScreen(model: app.saved, open: app.open) { select(.shop) }
        case .bag: BagScreen(model: app.bag, open: app.open, checkout: startCheckout) { select(.shop) }
        case .orders: OrdersScreen(model: app.orders, open: { id in withAnimation(motion(Motion.settle)) { app.follow(id) } }, browse: { select(.shop) })
        }
    }

    private func select(_ tab: ShopTab) {
        app.tab = tab
        // Orders move by themselves as time passes.
        if tab == .orders, visited.contains(.orders) { Task { await app.orders.load() } }
    }

    private func startCheckout() {
        Task { await app.openCheckout() }
    }

    private func closeCheckout() {
        let isDone = app.checkout?.machine.order != nil
        withAnimation(motion(Motion.settle)) { app.closeCheckout() }
        if isDone { app.tab = .shop }
    }

    private func openBag() {
        app.tab = .bag
        withAnimation(Motion.fade) { app.closeProduct() }
    }

    // MARK: Into the bag

    private func fly(_ flight: Flight) {
        guard !motion.isReduced, flight.from.width > 1 else { return land(nil) }
        app.launch(flight)
    }

    private func land(_ flight: Flight?) {
        Haptics.land()
        withAnimation(motion(Motion.nudge)) {
            if let flight { app.land(flight) }
        }
    }

    // MARK: Notes

    @ViewBuilder private var notes: some View {
        Group {
            if let removed = app.bag.removed, app.tab == .bag, app.checkout == nil, app.product == nil {
                Toast(message: "\(removed.line.product.name) removed from your bag.", actionTitle: "Undo") {
                    withAnimation(motion(Motion.settle)) { app.bag.undoRemove() }
                } dismiss: { withAnimation(motion(Motion.settle)) { app.bag.dismissUndo() } }
            } else if app.bag.saveFault != nil || app.saved.saveFault != nil {
                Toast(message: "That change could not be saved and has been undone.") {
                    withAnimation(motion(Motion.settle)) {
                        app.bag.dismissSaveFault()
                        app.saved.dismissSaveFault()
                    }
                }
            }
        }
        .padding(.bottom, WordBar.height + 12)
        .transition(.opacity)
    }
}

#Preview {
    RootView(app: AppModel(repository: PreviewShop.repository()))
}
