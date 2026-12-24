import SwiftUI
import UIKit

/// Scrolls the page under something being carried to its edge.
///
/// SwiftUI can only be told where to scroll to, not by how much, before iOS 18. So this holds the scroll view.
@MainActor
final class PageScroller {
    fileprivate(set) weak var page: UIScrollView?
    private let clock = FrameClock()
    private var speed = 0.0

    /// Scrolls for as long as the finger stays near an edge.
    /// - Parameters:
    ///   - y: The finger's height in the window.
    ///   - foot: How much of the page's foot is covered by something that is not part of its inset.
    ///   - moved: How far the page has just gone, once for every frame.
    func pull(at y: CGFloat, foot: CGFloat, moved: @escaping (CGFloat) -> Void) {
        guard let page, let superview = page.superview else { return }
        let frame = superview.convert(page.frame, to: nil), inset = page.adjustedContentInset
        speed = EdgePull.speed(at: y, top: frame.minY + inset.top, bottom: frame.maxY - inset.bottom - foot)
        guard speed != 0 else { return stop() }
        clock.run { [weak self] seconds in
            guard let self, let page = self.page else { return }
            let before = page.contentOffset.y, inset = page.adjustedContentInset
            let last = max(page.contentSize.height - page.bounds.height + inset.bottom, -inset.top)
            page.contentOffset.y = min(max(before + self.speed * seconds, -inset.top), last)
            if page.contentOffset.y != before { moved(page.contentOffset.y - before) }
        }
    }

    func stop() {
        speed = 0
        clock.stop()
    }
}

/// Lies behind a page and tells the scroller which scroll view it is in.
struct PageFinder: UIViewRepresentable {
    let scroller: PageScroller

    func makeUIView(context: Context) -> Probe { Probe(scroller) }
    func updateUIView(_ probe: Probe, context: Context) {}

    final class Probe: UIView {
        private let scroller: PageScroller

        init(_ scroller: PageScroller) {
            self.scroller = scroller
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            var view = superview
            while let next = view, !(next is UIScrollView) { view = next.superview }
            scroller.page = view as? UIScrollView
        }
    }
}
