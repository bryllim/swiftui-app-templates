import SwiftUI

/// The icon set. A 24 x 24 grid, one 1.5 pt line, round ends, and nothing drawn that is not needed to know what
/// it is.
enum Icon: String, CaseIterable, Sendable {
    case plus, minus, close, chevronDown, chevronRight, pencil, trash, grip, sliders, undo, search, order

    var data: String {
        switch self {
        case .plus: "M12 5V19M5 12H19"
        case .minus: "M5 12H19"
        case .close: "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5"
        case .chevronDown: "M6 9.25L12 15.25L18 9.25"
        case .chevronRight: "M9.25 6L15.25 12L9.25 18"
        case .pencil: "M5 19L5.9 15.1L15.9 5.1A1.6 1.6 0 0 1 18.2 5.1L18.9 5.8A1.6 1.6 0 0 1 18.9 8.1L8.9 18.1Z"
        case .trash: "M5 7H19M9.5 7V4.75H14.5V7M6.75 7L7.6 19.25H16.4L17.25 7"
        case .grip: "M5 9.5H19M5 14.5H19"
        case .sliders: "M4 8.5H13M18 8.5H20M4 15.5H6M11 15.5H20M15.5 6a2.5 2.5 0 1 1 -.01 0ZM8.5 13a2.5 2.5 0 1 1 -.01 0Z"
        case .undo: "M8.5 5.5L4.5 9.5L8.5 13.5M4.5 9.5H14.5A4.75 4.75 0 0 1 14.5 19H9"
        case .search: "M11 4.75a6.25 6.25 0 1 1 -.01 0ZM15.6 15.6L19.5 19.5"
        case .order: "M9 7H20M9 12H20M9 17H20M4.5 7H5M4.5 12H5M4.5 17H5"
        }
    }
}

struct IconView: View {
    let icon: Icon
    @ScaledMetric private var size: CGFloat

    init(_ icon: Icon, size: CGFloat = 24) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        // Icons support the words beside them, so they stop growing well before the words do.
        let side = min(size, 40)
        IconShape(data: icon.data)
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// Any 24 x 24 path data, scaled to fit.
struct IconShape: Shape {
    let data: String

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        return SVGPath.path(from: data).applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale)
        )
    }
}

#Preview("All icons") {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 26) {
        ForEach(Icon.allCases, id: \.self) { icon in
            VStack(spacing: 6) {
                IconView(icon, size: 34)
                Text(icon.rawValue).type(.small)
            }
        }
    }
    .padding(20)
}
