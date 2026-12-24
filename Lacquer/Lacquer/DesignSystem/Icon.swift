import SwiftUI

/// The icon set. Every icon is path data on a 24-point grid, drawn with one 1.5-point round-ended line.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case play, pause, next, previous, queue, more, down, close, search, list, shelf, back, forward, plus, shuffle, repeats, repeatsOne, sleep, check, grip

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    /// Solid shapes, for the three controls that have to be found without looking.
    var isSolid: Bool { [.play, .pause].contains(self) }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        case .play: "M7.8 5.2 L18.6 11.4 A0.7 0.7 0 0 1 18.6 12.6 L7.8 18.8 A0.7 0.7 0 0 1 6.75 18.2 L6.75 5.8 A0.7 0.7 0 0 1 7.8 5.2 Z"
        case .pause: "M7.2 5.5 h1.6 a0.7 0.7 0 0 1 0.7 0.7 v11.6 a0.7 0.7 0 0 1 -0.7 0.7 h-1.6 a0.7 0.7 0 0 1 -0.7 -0.7 v-11.6 a0.7 0.7 0 0 1 0.7 -0.7 Z M15.2 5.5 h1.6 a0.7 0.7 0 0 1 0.7 0.7 v11.6 a0.7 0.7 0 0 1 -0.7 0.7 h-1.6 a0.7 0.7 0 0 1 -0.7 -0.7 v-11.6 a0.7 0.7 0 0 1 0.7 -0.7 Z"
        case .next: "M5.5 6 L15 12 L5.5 18 Z M18.5 6 V18"
        case .previous: "M18.5 6 L9 12 L18.5 18 Z M5.5 6 V18"
        case .queue: "M4.5 7 H19.5 M4.5 12 H19.5 M4.5 17 H12.5"
        case .more: "M6 12h.01 M12 12h.01 M18 12h.01"
        case .down: "M5.5 9 L12 15.5 L18.5 9"
        case .close: "M6 6 L18 18 M18 6 L6 18"
        case .search: "M4.5 10.5 A6 6 0 1 1 16.5 10.5 A6 6 0 1 1 4.5 10.5 Z M15 15 L19.5 19.5"
        case .list: "M4.5 6.5 H19.5 M4.5 12 H19.5 M4.5 17.5 H19.5"
        case .shelf: "M5 5 V19 M8.5 5 V19 M12 5 V19 M16 5.3 L19.6 18.6"
        case .back: "M14.5 5 L7.5 12 L14.5 19"
        case .forward: "M9.5 5 L16.5 12 L9.5 19"
        case .shuffle: "M4 7 H6.5 C11.5 7 12.5 17 17.5 17 H20 M4 17 H6.5 C8.4 17 9.7 15.6 10.7 13.9 M13.3 10.1 C14.3 8.4 15.6 7 17.5 7 H20 M17.5 4.5 L20 7 L17.5 9.5 M17.5 14.5 L20 17 L17.5 19.5"
        case .repeats: "M4.5 11 V10 A3.5 3.5 0 0 1 8 6.5 H19 M16.5 4 L19 6.5 L16.5 9 M19.5 13 V14 A3.5 3.5 0 0 1 16 17.5 H5 M7.5 15 L5 17.5 L7.5 20"
        case .repeatsOne: "M4.5 11 V10 A3.5 3.5 0 0 1 8 6.5 H19 M16.5 4 L19 6.5 L16.5 9 M19.5 13 V14 A3.5 3.5 0 0 1 16 17.5 H5 M7.5 15 L5 17.5 L7.5 20 M11 10.8 L12.5 9.9 V14.2"
        case .sleep: "M19.5 14.2 A8 8 0 1 1 9.8 4.5 A6.4 6.4 0 0 0 19.5 14.2 Z"
        case .check: "M5 12.5 L10 17.5 L19.5 7"
        case .grip: "M6 9.5 H18 M6 14.5 H18"
        case .plus: "M12 4.5 V19.5 M4.5 12 H19.5"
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
        let side = min(size, 44), weight = (icon == .more ? 2.6 : 1.5) * min(side, 28) / 24
        Group {
            if icon.isSolid {
                IconShape(icon: icon).fill()
            } else {
                IconShape(icon: icon).stroke(style: StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round))
            }
        }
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
        ForEach(Icon.allCases) { IconView($0, size: 34) }
    }
    .padding()
}
