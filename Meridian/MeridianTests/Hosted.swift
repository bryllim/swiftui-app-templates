import SwiftUI
import Testing
import UIKit
@testable import Meridian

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
        host = UIHostingController(rootView: view.meridianPalette())
        window.rootViewController = host
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }

    /// What VoiceOver can reach: beside something modal, nothing else.
    var elements: [Element] { Self.collect(host.view, heedsModals: true) }
    /// What is there, reachable or not.
    var everything: [Element] { Self.collect(host.view, heedsModals: false) }
    var bounds: CGRect { window.bounds }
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

    /// Does one of the things VoiceOver offers for a row by name.
    func act(_ name: String, on label: String) async throws {
        func action() -> UIAccessibilityCustomAction? {
            elements.last { $0.label.hasPrefix(label) }?.object.accessibilityCustomActions?.first { $0.name == name }
        }
        try #require(await eventually { action() != nil }, "nothing to \(name) on \(label) in \(labels)")
        let found = try #require(action())
        #expect(found.actionHandler?(found) == true)
    }

    /// Everything that scrolls up and down, back to front.
    var pages: [UIScrollView] { Self.scrollViews(in: window).filter { !($0 is UITextView) && $0.contentSize.height > $0.bounds.height } }

    /// Where on the screen something scrolls sideways.
    var strips: [CGRect] {
        Self.scrollViews(in: window).filter { !($0 is UITextView) && $0.contentSize.width > $0.bounds.width + 1 }.map { $0.convert($0.bounds, to: nil) }
    }

    /// Every text field with its frame in the window.
    var fields: [(field: UITextField, frame: CGRect)] { Self.fields(in: window).map { ($0, $0.convert($0.bounds, to: nil)) } }

    private static func fields(in view: UIView) -> [UITextField] { view.subviews.flatMap { [$0 as? UITextField].compactMap { $0 } + fields(in: $0) } }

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

    private static func collect(_ object: NSObject, heedsModals: Bool) -> [Element] {
        if object.isAccessibilityElement {
            return [Element(label: object.accessibilityLabel ?? "", value: object.accessibilityValue ?? "", frame: object.accessibilityFrame,
                            traits: object.accessibilityTraits, object: object)]
        }
        if (object as? UIView)?.isHidden == true || object.accessibilityElementsHidden { return [] }
        let children = object.accessibilityElements as? [NSObject] ?? (object as? UIView)?.subviews ?? []
        let modal = heedsModals ? children.last(where: \.accessibilityViewIsModal) : nil
        return (modal.map { [$0] } ?? children).flatMap { collect($0, heedsModals: heedsModals) }
    }
}
