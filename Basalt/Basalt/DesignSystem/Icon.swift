import SwiftUI

/// The icon set. Every icon is path data on a 24-point grid with 3 points of clear space, drawn
/// with one 1.5-point round-ended line.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case garden, ridges, sliders, plus, close, down, check

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        // Two rings of raked sand round a stone that is not quite in the middle.
        case .garden: """
            M9.4 12.4 C9.3 10.9 10.5 9.8 12.1 9.8 C13.7 9.8 14.7 10.8 14.6 12.2 C14.5 13.6 13.4 14.3 11.9 14.3 C10.4 14.3 9.5 13.7 9.4 12.4 Z \
            M18.2 14.2 C17.3 16.6 15 18 12 18 C8.4 18 5.9 15.6 5.9 12.2 C5.9 8.6 8.4 6.1 12.1 6.1 C14.3 6.1 16.1 6.9 17.2 8.3 \
            M21 12 A9 9 0 0 1 12 21 M3 12 A9 9 0 0 1 12 3
            """
        // Three raked lines that rise over the same hour.
        case .ridges: "M3 8.5 H6 C9 8.5 9 4 12 4 C15 4 15 8.5 18 8.5 H21 M3 14 H6 C9 14 9.5 10.5 12 10.5 C14.5 10.5 15 14 18 14 H21 M3 19.5 H6.5 C9 19.5 10 17 12 17 C14 17 15 19.5 17.5 19.5 H21"
        case .sliders: "M4 8 H12.5 M17.5 8 H20 M12.5 8 A2.5 2.5 0 1 1 17.5 8 A2.5 2.5 0 1 1 12.5 8 Z M4 16 H6.5 M11.5 16 H20 M6.5 16 A2.5 2.5 0 1 1 11.5 16 A2.5 2.5 0 1 1 6.5 16 Z"
        case .plus: "M12 4.5 V19.5 M4.5 12 H19.5"
        case .close: "M6 6 L18 18 M18 6 L6 18"
        case .down: "M6 9.5 L12 15.5 L18 9.5"
        case .check: "M5 12.5 L10 17.5 L19 7"
        }
    }
}

struct IconView: View {
    var icon: Icon
    @ScaledMetric private var size: CGFloat
    @Environment(\.isOutlined) private var isOutlined

    init(_ icon: Icon, size: CGFloat = 24) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        // Icons stop growing before they crowd out the words beside them.
        let side = min(size, 36)
        IconShape(icon: icon)
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
            // A mark this small needs no outline of its own. It is only quieter until it can be used.
            .opacity(isOutlined ? 0.35 : 1)
            .accessibilityHidden(true)
    }
}

private struct IconShape: Shape {
    var icon: Icon

    func path(in rect: CGRect) -> Path {
        icon.path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}

#Preview("Icon set") {
    LazyVGrid(columns: Array(repeating: GridItem(), count: 4), spacing: 28) {
        ForEach(Icon.allCases) { IconView($0, size: 34) }
    }
    .padding()
    .foregroundStyle(Palette.dark.text.color)
    .background(Palette.dark.ground.color)
}
