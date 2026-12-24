import SwiftUI

/// The icon set. Every icon is path data on a 24-point grid with about 3 points of clear space, drawn with
/// one 1.5-point round-ended line.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case flight, train, stay, place, reservation
    case plus, close, back, forward, down, check, edit, caution, sun, bag, paper
    case minus, settings, money, swap, horizon

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        // A plane from above, climbing to the right.
        case .flight: "M20.2 3.8 C21.2 4.8 20.9 6.4 19.9 7.4 L16.6 10.7 L18.4 18.6 L16.6 20.4 L13.1 14.2 L9.6 17.7 L10 20 L8.7 21.3 L6.8 17.2 L2.7 15.3 L4 14 L6.3 14.4 L9.8 10.9 L3.6 7.4 L5.4 5.6 L13.3 7.4 L16.6 4.1 C17.6 3.1 19.2 2.8 20.2 3.8 Z"
        case .train: "M6 6.5 A3 3 0 0 1 9 3.5 H15 A3 3 0 0 1 18 6.5 V14 A3 3 0 0 1 15 17 H9 A3 3 0 0 1 6 14 Z M6 10.5 H18 M9.4 13.8 h.01 M14.6 13.8 h.01 M8.8 17 L6.5 20.5 M15.2 17 L17.5 20.5"
        case .stay: "M3.5 5.5 V19 M3.5 16 H20.5 V19 M20.5 16 V13 A3 3 0 0 0 17.5 10 H11 V16 M5.6 11.6 A1.9 1.9 0 1 1 9.4 11.6 A1.9 1.9 0 1 1 5.6 11.6 Z"
        case .place: "M12 20.8 C8.2 16.6 5.5 13.6 5.5 10 A6.5 6.5 0 0 1 18.5 10 C18.5 13.6 15.8 16.6 12 20.8 Z M9.7 10 A2.3 2.3 0 1 1 14.3 10 A2.3 2.3 0 1 1 9.7 10 Z"
        case .reservation: "M7.5 3.5 V9 M4.8 3.5 V7 A2.7 2.7 0 0 0 10.2 7 V3.5 M7.5 9.7 V20.5 M17 13.5 V20.5 M17 13.5 H14.2 C14.2 8.6 14.9 5 17 3.5 Z"
        case .plus: "M12 4.5 V19.5 M4.5 12 H19.5"
        case .minus: "M4.5 12 H19.5"
        // Two sliders on their tracks.
        case .settings: "M3.5 8 H12.4 M17.6 8 H20.5 M12.4 8 A2.6 2.6 0 1 1 17.6 8 A2.6 2.6 0 1 1 12.4 8 Z M3.5 16 H6.4 M11.6 16 H20.5 M6.4 16 A2.6 2.6 0 1 1 11.6 16 A2.6 2.6 0 1 1 6.4 16 Z"
        case .money: "M3.5 7.5 A2 2 0 0 1 5.5 5.5 H18.5 A2 2 0 0 1 20.5 7.5 V16.5 A2 2 0 0 1 18.5 18.5 H5.5 A2 2 0 0 1 3.5 16.5 Z M9.4 12 A2.6 2.6 0 1 1 14.6 12 A2.6 2.6 0 1 1 9.4 12 Z M6.6 12 h.01 M17.4 12 h.01"
        case .swap: "M7.5 4 V20 M7.5 20 L4 16.5 M7.5 20 L11 16.5 M16.5 20 V4 M16.5 4 L13 7.5 M16.5 4 L20 7.5"
        // The sun on the horizon.
        case .horizon: "M3 16.5 H21 M7 16.5 A5 5 0 0 1 17 16.5 M12 5 V7.5 M4.6 9.4 L6.4 10.8 M19.4 9.4 L17.6 10.8 M8 20 H16"
        case .close: "M6 6 L18 18 M18 6 L6 18"
        case .back: "M14.5 5 L7.5 12 L14.5 19"
        case .forward: "M9.5 5 L16.5 12 L9.5 19"
        case .down: "M6 9.5 L12 15.5 L18 9.5"
        case .check: "M5 12.6 L9.8 17.4 L19 7"
        case .edit: "M4.5 19.5 L5.4 15.6 L16.2 4.8 L19.2 7.8 L8.4 18.6 Z"
        case .caution: "M12 4 L20.8 19.2 H3.2 Z M12 10 V14 M12 16.6 h.01"
        case .sun: "M8 12 A4 4 0 1 1 16 12 A4 4 0 1 1 8 12 Z M12 3 V4.6 M12 19.4 V21 M3 12 H4.6 M19.4 12 H21 M5.6 5.6 L6.8 6.8 M17.2 17.2 L18.4 18.4 M18.4 5.6 L17.2 6.8 M6.8 17.2 L5.6 18.4"
        case .bag: "M5 9.5 A2 2 0 0 1 7 7.5 H17 A2 2 0 0 1 19 9.5 V18.5 A2 2 0 0 1 17 20.5 H7 A2 2 0 0 1 5 18.5 Z M9 7.5 V5.5 A2 2 0 0 1 11 3.5 H13 A2 2 0 0 1 15 5.5 V7.5 M9.5 11.5 V16.5 M14.5 11.5 V16.5"
        case .paper: "M6 5.5 A2 2 0 0 1 8 3.5 H16 A2 2 0 0 1 18 5.5 V18.5 A2 2 0 0 1 16 20.5 H8 A2 2 0 0 1 6 18.5 Z M9.5 9.5 A2.5 2.5 0 1 1 14.5 9.5 A2.5 2.5 0 1 1 9.5 9.5 Z M9.5 16 H14.5"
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
        IconShape(icon: icon)
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .round, lineJoin: .round))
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
