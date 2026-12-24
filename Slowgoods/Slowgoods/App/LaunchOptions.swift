#if DEBUG
import SwiftUI

/// Reaches any screen in any state from the command line. See the README for the full list.
///
///     -screen bag -state empty -appearance dark
@MainActor
struct LaunchOptions {
    private let values: [String: String]

    init(_ arguments: [String]) {
        var values: [String: String] = [:]
        for (key, value) in zip(arguments, arguments.dropFirst()) where key.hasPrefix("-") && !value.hasPrefix("-") {
            values[String(key.dropFirst())] = value
        }
        self.values = values
    }

    var appearance: ColorScheme? {
        switch values["appearance"] {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    private var scenario: ScenarioRepository.Scenario {
        switch values["state"] {
        case "loading": .stalled
        case "slow": .slow(.seconds(2))
        case "empty": .empty
        // Long enough to look at. Retry works once it has passed.
        case "error": .outage(.seconds(4), .offline)
        default: .normal
        }
    }

    func makeApp() -> AppModel {
        let url = LocalShopRepository.defaultURL()
        if values["reset"] == "yes" { try? FileManager.default.removeItem(at: url) }
        // A state other than the normal one is a rehearsal, and must not touch real data.
        let isRehearsal = scenario != .normal || values["step"] != nil
        let base = LocalShopRepository(storage: isRehearsal ? .memory : .file(url), firstLaunch: .seeded())
        let app = AppModel(repository: ScenarioRepository(base, scenario: scenario))
        if let category = values["category"].flatMap(Category.init) { app.shop.show(category) }
        open(values["screen"] ?? "shop", in: app)
        return app
    }

    private func open(_ screen: String, in app: AppModel) {
        switch screen {
        case "product":
            app.open(ItemKey(productID: values["product"] ?? "patience", variantID: values["variant"] ?? ""), from: .zero)
        case "search":
            app.tab = .search
            app.search.filter = ShopFilter(text: values["query"] ?? "")
            app.search.showsFilters = values["filters"] == "open"
        case "saved": app.tab = .saved
        case "bag": app.tab = .bag
        case "orders": app.tab = .orders
        case "order":
            app.tab = .orders
            app.follow(nil)
        case "checkout":
            app.tab = .bag
            Task { await openCheckout(in: app) }
        default: break
        }
    }

    /// `-step payment`, `-step declined` or `-step placed` walks the real checkout to that point.
    private func openCheckout(in app: AppModel) async {
        await app.openCheckout()
        guard let step = values["step"], let checkout = app.checkout else { return }
        await checkout.load()
        checkout.continueToPayment()
        guard step != "payment" else { return }
        checkout.demoOutcome = step == "declined" ? .decline : .approve
        await checkout.pay()
    }
}
#endif
