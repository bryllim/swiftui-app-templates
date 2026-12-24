@testable import Facet
import SwiftUI
import Testing
import UIKit

/// SwiftUI only describes itself to VoiceOver when something is listening, and on a new simulator
/// nothing is. This turns on the simulator's own automation switch, as UI testing tools do. It is
/// not public API, so it stays in the tests.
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

/// A view in a real window, read the way VoiceOver reads it. Unlike a view model test this
/// covers layout: where things are, what is in front, and what has the keyboard.
@MainActor
final class Hosted {
    struct Element {
        var label: String
        var value: String
        var frame: CGRect
        var traits: UIAccessibilityTraits
        var object: NSObject

        var isButton: Bool { traits.contains(.button) }
    }

    private let window: UIWindow
    private let host: UIViewController

    init(_ view: some View, size: CGSize = CGSize(width: 393, height: 852)) throws {
        try #require(Listening.isOn, "accessibility could not be turned on")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        host = UIHostingController(rootView: view.facetPalette())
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

    /// How tall the contents of everything that scrolls up and down are, back to front.
    /// A text field of several lines is a scroll view too, but not one of these.
    var scrollHeights: [CGFloat] {
        Self.scrollViews(in: window).filter { !($0 is UITextView) }.map(\.contentSize).filter { $0.height > 60 }.map(\.height)
    }

    /// Presses a button as VoiceOver would.
    func press(_ label: String) async throws {
        try #require(await eventually { self.button(label) != nil }, "no \(label) in \(labels)")
        #expect(button(label)?.object.accessibilityActivate() == true, "\(label) could not be pressed")
    }

    /// Makes the escape gesture with something in focus. Whatever holds it is asked in turn, from the inside out.
    func escape(from label: String) -> Bool {
        var asked: NSObject? = elements.last { $0.label.contains(label) }?.object
        while let object = asked {
            if object.accessibilityPerformEscape() { return true }
            asked = (object as? UIAccessibilityElement)?.accessibilityContainer as? NSObject
                ?? object.value(forKey: "accessibilityContainer") as? NSObject ?? (object as? UIView)?.superview
        }
        return false
    }

    /// Types into whatever has the keyboard.
    func type(_ text: String) async throws {
        try #require(await eventually { self.typing != nil }, "nothing has the keyboard")
        typing?.insertText(text)
    }

    private var typing: (any UIKeyInput)? { Self.firstResponder(in: window) as? any UIKeyInput }

    private static func firstResponder(in view: UIView) -> UIView? {
        view.isFirstResponder ? view : view.subviews.lazy.compactMap(firstResponder).first
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { [$0 as? UIScrollView].compactMap { $0 } + scrollViews(in: $0) }
    }

    private static func collect(_ object: NSObject) -> [Element] {
        if object.isAccessibilityElement {
            return [Element(label: object.accessibilityLabel ?? "", value: object.accessibilityValue ?? "", frame: object.accessibilityFrame,
                            traits: object.accessibilityTraits, object: object)]
        }
        if (object as? UIView)?.isHidden == true || object.accessibilityElementsHidden { return [] }
        let children = object.accessibilityElements as? [NSObject] ?? (object as? UIView)?.subviews ?? []
        return children.flatMap(collect)
    }
}
