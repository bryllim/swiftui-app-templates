import SwiftUI

/// The icon set. Every icon is path data on a 24-point grid with 3 points of clear
/// space, drawn with one 1.5-point round-ended line. Dots are lines of no length.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case disc, dots, sliders, rows, plus, minus, close, back, forward, edit, grip

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        case .disc: "M4 12 A8 8 0 1 1 20 12 A8 8 0 1 1 4 12 Z"
        case .dots: "M5.5 5.5h.01 M12 5.5h.01 M18.5 5.5h.01 M5.5 12h.01 M12 12h.01 M18.5 12h.01 M5.5 18.5h.01 M12 18.5h.01 M18.5 18.5h.01"
        case .sliders: "M4 8 H12.5 M17.5 8 H20 M12.5 8 A2.5 2.5 0 1 1 17.5 8 A2.5 2.5 0 1 1 12.5 8 Z M4 16 H6.5 M11.5 16 H20 M6.5 16 A2.5 2.5 0 1 1 11.5 16 A2.5 2.5 0 1 1 6.5 16 Z"
        case .rows: "M4.5 7h.01 M4.5 12h.01 M4.5 17h.01 M9 7 H20 M9 12 H20 M9 17 H20"
        case .plus: "M12 4.5 V19.5 M4.5 12 H19.5"
        case .minus: "M4.5 12 H19.5"
        case .close: "M6 6 L18 18 M18 6 L6 18"
        case .back: "M14.5 5 L7.5 12 L14.5 19"
        case .forward: "M9.5 5 L16.5 12 L9.5 19"
        case .edit: "M4.5 19.5 L5.4 15.6 L16.2 4.8 L19.2 7.8 L8.4 18.6 Z"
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
        let side = min(size, 36)
        let weight = icon == .dots ? 2.6 : 1.5
        IconShape(icon: icon)
            .stroke(style: StrokeStyle(lineWidth: weight * side / 24, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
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
    LazyVGrid(columns: Array(repeating: GridItem(), count: 5), spacing: 28) {
        ForEach(Icon.allCases) { icon in
            VStack(spacing: 6) {
                IconView(icon, size: 34)
                Text(icon.rawValue).textStyle(.small)
            }
        }
    }
    .padding()
    .foregroundStyle(Palette.dark.text.color)
    .background(Palette.dark.ground.color)
}
