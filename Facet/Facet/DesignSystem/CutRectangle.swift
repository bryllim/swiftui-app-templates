import SwiftUI

/// A rectangle with its corners cut off, the outline of an emerald cut. Buttons and surfaces use it where another
/// app would have rounded corners.
struct CutRectangle: InsettableShape {
    var corner: CGFloat = 12
    private var inset: CGFloat = 0

    init(corner: CGFloat = 12) { self.corner = corner }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), c = max(0, min(corner - inset * 0.586, min(r.width, r.height) / 2))
        return Path { path in
            path.addLines([
                CGPoint(x: r.minX + c, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c),
                CGPoint(x: r.maxX, y: r.maxY - c), CGPoint(x: r.maxX - c, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY),
                CGPoint(x: r.minX, y: r.maxY - c), CGPoint(x: r.minX, y: r.minY + c)
            ])
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> CutRectangle {
        var shape = self
        shape.inset += amount
        return shape
    }
}
