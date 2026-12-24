import SwiftUI

/// The icon set. Every icon is path data on a 24-point grid with 3 points of clear space, drawn with one 1.5-point
/// line. Corners are cut rather than rounded, like everything else in the app.
enum Icon: String, CaseIterable, Identifiable, Sendable {
    case close, back, undo, plus, minus, sliders, pencil, grip, search
    case recall, choose, type, listen

    var id: String { rawValue }

    var path: Path { Self.paths[self, default: Path()] }

    private static let paths = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.path($0.data)) })

    private var data: String {
        switch self {
        case .close: "M6 6 L18 18 M18 6 L6 18"
        case .undo: "M8.5 4.5 L4.5 8.5 L8.5 12.5 M4.5 8.5 H15 L19.5 13 V15 L15 19.5 H9"
        case .plus: "M12 4.5 V19.5 M4.5 12 H19.5"
        case .sliders: "M4 8 H12.5 M17.5 8 H20 M15 5.5 L17.5 8 L15 10.5 L12.5 8 Z M4 16 H6.5 M11.5 16 H20 M9 13.5 L11.5 16 L9 18.5 L6.5 16 Z"
        case .back: "M14.5 5 L7.5 12 L14.5 19"
        case .minus: "M4.5 12 H19.5"
        case .pencil: "M5 19 V15.5 L15.5 5 L19 8.5 L8.5 19 Z M13 7.5 L16.5 11"
        case .grip: "M5 9 H19 M5 15 H19"
        case .search: "M8 4 H13 L17 8 V13 L13 17 H8 L4 13 V8 Z M15 15 L20 20"
        case .recall: "M12 3.5 L20.5 12 L12 20.5 L3.5 12 Z M12 3.5 V20.5"
        case .choose: "M8 4 L11.5 7.5 L8 11 L4.5 7.5 Z M16 4 L19.5 7.5 L16 11 L12.5 7.5 Z M8 13 L11.5 16.5 L8 20 L4.5 16.5 Z M16 13 L19.5 16.5 L16 20 L12.5 16.5 Z"
        case .type: "M9 4.5 H15 M12 4.5 V15 M9 15 H15 M4 19.5 H20"
        case .listen: "M5 10 V14 M8.5 7 V17 M12 4 V20 M15.5 8 V16 M19 10.5 V13.5"
        }
    }
}

extension StudyMode {
    var icon: Icon {
        switch self {
        case .recall: .recall
        case .choose: .choose
        case .type: .type
        case .listen: .listen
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
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .butt, lineJoin: .miter))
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
