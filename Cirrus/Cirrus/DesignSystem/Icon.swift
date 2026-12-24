import SwiftUI

/// The icon set: path data on a 24-point grid with one 1.5-point round-ended line.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case places, settings, back, forward, up, close, search, grip

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        // Three horizons, one above another, as the places are stacked.
        case .places: "M4 6.5 H20 M4 12 H20 M4 17.5 H13"
        case .settings: "M4 8 H12.6 M17.4 8 H20 M12.6 8 A2.4 2.4 0 1 1 17.4 8 A2.4 2.4 0 1 1 12.6 8 Z M4 16 H6.6 M11.4 16 H20 M6.6 16 A2.4 2.4 0 1 1 11.4 16 A2.4 2.4 0 1 1 6.6 16 Z"
        case .back: "M14 6 L8 12 L14 18"
        case .forward: "M10 6 L16 12 L10 18"
        case .up: "M6 14 L12 8 L18 14"
        case .close: "M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5"
        case .search: "M5 10.8 A5.8 5.8 0 1 1 16.6 10.8 A5.8 5.8 0 1 1 5 10.8 Z M15 15 L19.5 19.5"
        case .grip: "M5 9.5 H19 M5 14.5 H19"
        }
    }
}

struct IconView: View {
    var icon: Icon
    @ScaledMetric private var size: CGFloat

    init(_ icon: Icon, size: CGFloat = 24) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        // Icons stop growing before they crowd out the words beside them.
        let side = min(size, 34)
        icon.path.applying(CGAffineTransform(scaleX: side / 24, y: side / 24))
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

#Preview("Icon set") {
    HStack(spacing: 28) { ForEach(Icon.allCases) { IconView($0, size: 34) } }.padding()
}
