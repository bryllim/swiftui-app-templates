import SwiftUI
import Testing
import UIKit
@testable import Pearl

/// SwiftUI only describes itself to VoiceOver when something is listening, and on a new simulator
/// nothing is. This turns on the simulator's own automation switch, as UI testing tools do. It is not
/// public API, so it stays in the tests.
@MainActor
enum Listening {
    static let isOn: Bool = {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        guard let library = dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW),
              let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return false }
        unsafeBitCast(symbol, to: (@convention(c) (Int32) -> Void).self)(1)
        return true
    }()
}

/// Views put in a real window, for what only shows there: what VoiceOver can reach, and what scrolls.
@MainActor
@Suite("Hosted views")
struct HostedViewTests {
    init() throws { try #require(Listening.isOn, "accessibility could not be turned on") }

    private func show<Content: View>(_ content: Content, width: CGFloat = 393) async throws -> (UIWindow, UIHostingController<Content>) {
        let host = UIHostingController(rootView: content)
        // Without a scene, nothing in the window animates or scrolls.
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 700)
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(400))
        return (window, host)
    }

    /// Every element under a view, found the way VoiceOver finds them.
    private func elements(in element: NSObject, depth: Int = 0) -> [NSObject] {
        guard depth < 40 else { return [] }
        let children = (element.accessibilityElements as? [NSObject]) ?? (element as? UIView)?.subviews ?? []
        return [element] + children.flatMap { elements(in: $0, depth: depth + 1) }
    }

    private func labels(in view: UIView) -> [String] { elements(in: view).compactMap(\.accessibilityLabel) }

    private func scrollView(in view: UIView) -> UIScrollView? {
        (view as? UIScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    @Test("Each category in the strip can be reached, and the scroll view is not an element itself")
    func categories() async throws {
        let (window, host) = try await show(CategoryPicker(categories: Category.starters, selection: .constant(nil)))
        defer { window.isHidden = true }
        let found = labels(in: host.view)
        #expect(found.contains("Category"))
        #expect(found.contains("Groceries"))
        #expect(scrollView(in: host.view)?.accessibilityLabel == nil)
    }

    @Test("Each currency can be reached when the row has to scroll")
    func currencies() async throws {
        let row = ChoiceRow(options: Currency.offered, selection: .constant(.usd), title: \.code, label: "Currency")
        let (window, host) = try await show(row, width: 240)
        defer { window.isHidden = true }
        let found = labels(in: host.view)
        #expect(found.contains("Currency"))
        #expect(found.contains("USD"))
        #expect(scrollView(in: host.view)?.accessibilityLabel == nil)
    }

    @Test("A row that swipes offers edit and delete on the row itself")
    func rowActions() async throws {
        let ledger = SeedLedger.make(today: Fixture.today)
        let item = try #require(TransactionItem.items(ledger.transactions, in: ledger).first)
        let row = SwipeRow(leading: DayGutter.width, onEdit: {}, onDelete: {}) {
            TransactionRow(item: item, money: MoneyFormat(currency: .usd))
        }
        let (window, host) = try await show(row)
        defer { window.isHidden = true }
        let element = try #require(elements(in: host.view).first { $0.accessibilityLabel?.contains(item.title) == true })
        let actions = (element.accessibilityCustomActions ?? []).map(\.name)
        #expect(Set(actions).isSuperset(of: ["Edit", "Delete"]))
    }

    @Test("The chosen category is brought into view at the largest text size")
    func chosenCategory() async throws {
        func picker(_ id: UUID?) -> some View {
            CategoryPicker(categories: Category.starters, selection: .constant(id)).environment(\.dynamicTypeSize, .accessibility5)
        }
        let (window, host) = try await show(picker(nil))
        defer { window.isHidden = true }
        let strip = try #require(scrollView(in: host.view))
        #expect(strip.contentOffset.x <= 0)
        host.rootView = picker(Category.eatingOut.id)
        try await Task.sleep(for: .seconds(1))
        #expect(strip.contentOffset.x > 100, "\(strip.contentOffset) of \(strip.contentSize) in \(strip.bounds.size)")
    }
}
