import SwiftUI

/// Where the page comes to rest: on the window or on the detail, never part way, where neither is whole.
struct PageRest: ScrollTargetBehavior {
    /// How far down the page the detail begins. It is more than a screen when large type has made the window taller.
    var detail: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.y = Self.rest(target.rect.minY, from: context.originalTarget.rect.minY, view: context.containerSize.height, detail: detail)
    }

    /// - Parameters:
    ///   - offset: Where the page would stop if left alone.
    ///   - start: Where it was when the finger came down.
    static func rest(_ offset: CGFloat, from start: CGFloat, view: CGFloat, detail: CGFloat) -> CGFloat {
        // The furthest the window can be pulled up and still fill the screen.
        let window = max(detail - view, 0)
        // A flick from the window stops at the first section instead of running past it.
        if offset >= detail { return start < detail - 1 ? detail : offset }
        guard offset > window, detail > window else { return offset }
        // A fifth of the way is enough to mean it, in either direction.
        let share = (offset - window) / (detail - window)
        return share > (offset > start ? 0.2 : 0.8) ? detail : window
    }
}
