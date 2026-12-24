import SwiftUI
import Testing
import UIKit
@testable import Lacquer

/// SwiftUI only describes itself to VoiceOver when something is listening, and on a new simulator nothing is. This turns on
/// the simulator's own automation switch, as UI testing tools do. It is not public, so it stays in the tests.
@MainActor
enum VoiceOver {
    static let isListening: Bool = {
        let root = ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? ""
        guard let library = dlopen(root + "/usr/lib/libAccessibility.dylib", RTLD_NOW), let symbol = dlsym(library, "_AXSSetAutomationEnabled") else { return false }
        unsafeBitCast(symbol, to: (@convention(c) (Int32) -> Void).self)(1)
        return true
    }()
}

/// A view in a real window, read the way VoiceOver reads it.
@MainActor
final class Hosted {
    struct Element {
        var label: String
        var value: String
        var frame: CGRect
        var traits: UIAccessibilityTraits
        var actions: [String]
        var object: NSObject

        var isButton: Bool { traits.contains(.button) }
    }

    private let window: UIWindow
    private let host: UIViewController

    init(_ view: some View, size: CGSize = CGSize(width: 393, height: 852)) throws {
        try #require(VoiceOver.isListening, "accessibility could not be turned on")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        host = UIHostingController(rootView: view.lacquerPalette())
        window.rootViewController = host
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }

    var elements: [Element] { Self.collect(host.view) }
    var labels: [String] { elements.map(\.label) }
    func element(_ label: String) -> Element? { elements.last { $0.label == label } }
    func button(_ label: String) -> Element? { elements.last { $0.label == label && $0.isButton } }

    /// Waits for something to be there to be heard.
    func hears(_ label: String) async -> Bool { await eventually { self.element(label) != nil } }

    /// Presses a button as VoiceOver would.
    func press(_ label: String) async throws {
        try #require(await eventually { self.button(label) != nil }, "no \(label) in \(labels)")
        #expect(button(label)?.object.accessibilityActivate() == true, "\(label) could not be pressed")
    }

    private static func collect(_ object: NSObject) -> [Element] {
        if object.isAccessibilityElement {
            return [Element(label: object.accessibilityLabel ?? "", value: object.accessibilityValue ?? "", frame: object.accessibilityFrame, traits: object.accessibilityTraits,
                            actions: object.accessibilityCustomActions?.map(\.name) ?? [], object: object)]
        }
        if (object as? UIView)?.isHidden == true || object.accessibilityElementsHidden { return [] }
        let children = object.accessibilityElements as? [NSObject] ?? (object as? UIView)?.subviews ?? []
        // Whatever is beside something modal can be seen and not reached.
        if let modal = children.last(where: \.accessibilityViewIsModal) { return collect(modal) }
        return children.flatMap(collect)
    }
}
