import SwiftUI

/// The icon set: one 1.5 point line on a 24 grid, round ends, plain geometry. Paste any SVG path data to add another.
enum Glyph: String, CaseIterable {
    case write = "M5.25 18.75 L6.2 15.2 L16.3 5.1 A1.8 1.8 0 0 1 18.9 7.7 L8.8 17.8 Z"
    case search = "M5 10.75 A5.75 5.75 0 1 1 16.5 10.75 A5.75 5.75 0 1 1 5 10.75 M15 15 L19.25 19.25"
    case lights = "M6 6 h.01 M12 6 h.01 M18 6 h.01 M6 12 h.01 M12 12 h.01 M18 12 h.01 M6 18 h.01 M12 18 h.01 M18 18 h.01"
    case sheets = "M7.5 4.75 H16.5 M6 8.25 H18 M7.25 11.75 H16.75 A2.25 2.25 0 0 1 19 14 V17 A2.25 2.25 0 0 1 16.75 19.25 H7.25 A2.25 2.25 0 0 1 5 17 V14 A2.25 2.25 0 0 1 7.25 11.75"
    case close = "M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5"
    case down = "M6 9.25 L12 15.25 L18 9.25"
    case left = "M14.75 6 L8.75 12 L14.75 18"
    case right = "M9.25 6 L15.25 12 L9.25 18"
    case tag = "M12.6 5 H17.5 A1.5 1.5 0 0 1 19 6.5 V11.4 L11.9 18.5 A1.5 1.5 0 0 1 9.8 18.5 L5.5 14.2 A1.5 1.5 0 0 1 5.5 12.1 Z M15.25 8.75 h.01"
    case bin = "M5 7.25 H19 M9.5 7 V5.5 A.75 .75 0 0 1 10.25 4.75 H13.75 A.75 .75 0 0 1 14.5 5.5 V7 M7 7.5 L7.6 17.9 A1.5 1.5 0 0 0 9.1 19.25 H14.9 A1.5 1.5 0 0 0 16.4 17.9 L17 7.5"
    case undo = "M8.5 5.5 L5 9 L8.5 12.5 M5.25 9 H14 A5 5 0 0 1 14 19 H9"
    case plus = "M12 5.5 V18.5 M5.5 12 H18.5"

    static let grid = 24.0
}

struct Icon: View {
    let glyph: Glyph
    private let limit: CGFloat
    @ScaledMetric private var size: CGFloat

    /// Icons grow with the text beside them, up to half as large again.
    init(_ glyph: Glyph, size: CGFloat = 24) {
        self.glyph = glyph
        limit = size * 1.5
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        let side = min(size, limit)
        GlyphShape(glyph: glyph)
            // The dots of the month icon are points on a line this wide.
            .stroke(style: StrokeStyle(lineWidth: (glyph == .lights ? 2.6 : 1.5) * side / Glyph.grid, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

private struct GlyphShape: Shape {
    let glyph: Glyph

    func path(in rect: CGRect) -> Path {
        SVGPath.parse(glyph.rawValue)
            .applying(CGAffineTransform(scaleX: rect.width / Glyph.grid, y: rect.height / Glyph.grid))
    }
}

#Preview("Icons") {
    LazyVGrid(columns: Array(repeating: GridItem(), count: 5), spacing: 24) {
        ForEach(Glyph.allCases, id: \.self) { Icon($0, size: 34) }
    }
    .padding()
}
