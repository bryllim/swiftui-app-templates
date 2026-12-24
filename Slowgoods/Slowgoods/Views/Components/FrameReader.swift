import SwiftUI

/// Remembers where a view is on screen without redrawing anything when it moves.
/// Scrolling changes these many times a second; only a tap ever reads one.
@MainActor
final class FrameBox {
    var rect: CGRect = .zero
    /// The picture in the view, if there is one.
    var photograph: Photograph?

    /// The object in the picture, in global coordinates. The view may be drawn at another scale than the picture was taken.
    var object: CGRect {
        guard let photograph, !photograph.object.isEmpty else { return .zero }
        let scale = rect.width / photograph.size.width, inner = photograph.object
        return CGRect(x: rect.minX + inner.minX * scale, y: rect.minY + inner.minY * scale, width: inner.width * scale, height: inner.height * scale)
    }
}

extension View {
    func tracksFrame(_ box: FrameBox) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box.rect = $0 }
    }
}
