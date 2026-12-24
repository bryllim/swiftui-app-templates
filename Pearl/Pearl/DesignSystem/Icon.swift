import SwiftUI

/// The icon set: a 24-point grid, one 1.5-point round-ended stroke, no fills.
/// To add one, draw it to match and paste its path data below.
enum IconName: String, CaseIterable, Sendable {
    // Navigation and actions
    case home, budgets, activity
    case plus, close, check, backspace, search, trash, pencil, calendar, plan, undo
    case left, right, down
    // Money
    case bill, income, goal
    // Categories
    case basket, cutlery, bus, house, cross, ticket, shirt, gift, paw, phone, book, cup, leaf, other

    /// Offered when making a category.
    static let categoryChoices: [IconName] = [
        .basket, .cutlery, .cup, .bus, .house, .leaf, .cross, .ticket, .book, .shirt, .gift, .paw, .phone, .other
    ]

    var data: String {
        switch self {
        case .home: "M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 0 0 0-17M7.4 12A4.6 4.6 0 0 1 12 7.4"
        case .budgets: "M13.48 3.63A8.5 8.5 0 0 1 16.25 19.36M14.2 20.21A8.5 8.5 0 0 1 3.63 13.48M3.53 11.26A8.5 8.5 0 0 1 11.26 3.53"
        case .activity: "M4 7h16M4 12h16M4 17h9"
        case .plus: "M12 5v14M5 12h14"
        case .close: "M6.5 6.5l11 11M17.5 6.5l-11 11"
        case .check: "M5 12.5l4.5 4.5L19 7.5"
        case .backspace: "M20 12H4.5M10 6l-6 6l6 6"
        case .search: "M11 4.5a6.5 6.5 0 1 0 0 13a6.5 6.5 0 0 0 0-13M15.7 15.7L20 20"
        case .trash: "M4.5 7h15M9.5 7V4h5v3M6.5 7l.8 13h9.4l.8-13"
        case .pencil: "M4.5 19.5l1-4.5L16 4.5l3.5 3.5L9 18.5z"
        case .calendar: "M4.5 6h15v13.5h-15zM4.5 10.5h15M8.5 3.5V6M15.5 3.5V6"
        case .plan: "M4 8h9M18 8h2M4 16h2M11 16h9M15.5 5.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 0 0 0-5M8.5 13.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 0 0 0-5"
        case .undo: "M8.5 5L4.5 9l4 4M4.5 9H14a5 5 0 0 1 0 10H9.5"
        case .left: "M14.5 5.5L8 12l6.5 6.5"
        case .right: "M9.5 5.5L16 12l-6.5 6.5"
        case .down: "M5.5 9.5L12 16l6.5-6.5"
        case .bill: "M6.5 3.5h11v17l-2.75-1.75L12 20.5l-2.75-1.75L6.5 20.5zM9.75 8.5h4.5M9.75 12.5h4.5"
        case .income: "M12 4v10.5M8 10.5l4 4l4-4M4.5 15.5v4h15v-4"
        case .goal: "M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 0 0 0-17M12 8a4 4 0 1 0 0 8a4 4 0 0 0 0-8"
        case .basket: "M3.5 9.5h17l-1.9 10H5.4zM8 9.5l3-5.5M16 9.5L13 4M9.5 13v3M14.5 13v3"
        case .cutlery: "M8 3.5v17M5 3.5v4a3 3 0 0 0 6 0v-4M16 20.5v-17c2 1.2 3 4 3 7.5h-3"
        case .bus: "M6 4.5h12A1.5 1.5 0 0 1 19.5 6v11h-15V6A1.5 1.5 0 0 1 6 4.5zM4.5 12h15M7.5 17v2.5M16.5 17v2.5"
        case .house: "M4 10.8L12 4l8 6.8v9.7H4zM9.5 20.5v-6h5v6"
        case .cross: "M9.2 4h5.6v5.2H20v5.6h-5.2V20H9.2v-5.2H4V9.2h5.2z"
        case .ticket: "M3.5 6.5h17V10a2 2 0 0 0 0 4v3.5h-17V14a2 2 0 0 0 0-4zM14 6.5v2M14 11v2M14 15.5v2"
        case .shirt: "M9 4L3.5 7l1.7 4.2L7.5 10v10h9V10l2.3 1.2L20.5 7L15 4a3 3 0 0 1-6 0z"
        case .gift: "M4 8.5h16v4H4zM5.5 12.5v8h13v-8M12 8.5v12M12 8.5L8.5 4M12 8.5L15.5 4"
        case .paw: "M12 12.5c2.8 0 4.5 2.2 4.5 4.2c0 1.8-1.4 3.3-4.5 3.3s-4.5-1.5-4.5-3.3c0-2 1.7-4.2 4.5-4.2zM6 8.8a1.5 1.7 0 1 0 0 3.4a1.5 1.7 0 0 0 0-3.4M10 4.5a1.5 1.8 0 1 0 0 3.6a1.5 1.8 0 0 0 0-3.6M14 4.5a1.5 1.8 0 1 0 0 3.6a1.5 1.8 0 0 0 0-3.6M18 8.8a1.5 1.7 0 1 0 0 3.4a1.5 1.7 0 0 0 0-3.4"
        case .phone: "M8 3.5h8A1.5 1.5 0 0 1 17.5 5v14a1.5 1.5 0 0 1-1.5 1.5H8A1.5 1.5 0 0 1 6.5 19V5A1.5 1.5 0 0 1 8 3.5zM11 17.5h2"
        case .book: "M12 6.5v13.5M12 6.5c-2-1.3-4.7-2-8-2V18c3.3 0 6 .7 8 2c2-1.3 4.7-2 8-2V4.5c-3.3 0-6 .7-8 2z"
        case .cup: "M4.5 7.5h12v7a4.5 4.5 0 0 1-4.5 4.5H9a4.5 4.5 0 0 1-4.5-4.5zM16.5 9.5H18a2.5 2.5 0 0 1 0 5h-1.5"
        case .leaf: "M5 19C5 10 10 5 19 5c0 9-5 14-14 14zM5 19l8-8"
        case .other: "M6 11a1 1 0 1 0 0 2a1 1 0 0 0 0-2M12 11a1 1 0 1 0 0 2a1 1 0 0 0 0-2M18 11a1 1 0 1 0 0 2a1 1 0 0 0 0-2"
        }
    }

    /// Parsed once, on first use.
    private static let paths: [IconName: Path] = Dictionary(
        uniqueKeysWithValues: allCases.map { ($0, SVGPath.parse($0.data) ?? Path()) }
    )

    var path: Path { Self.paths[self] ?? Path() }
}

/// An icon, sized with the text around it. Hidden from VoiceOver: whatever it sits in has the label.
struct Icon: View {
    @ScaledMetric private var size: CGFloat
    private let name: IconName
    private let maximumSize: CGFloat

    init(_ name: IconName, size: CGFloat = 24, relativeTo style: Font.TextStyle = .body, maximumScale: CGFloat = 1.6) {
        self.name = name
        maximumSize = size * maximumScale
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    /// For names kept in the model. Unknown ones show as "other".
    init(symbol: String, size: CGFloat = 24, maximumScale: CGFloat = 1.6) {
        self.init(IconName(rawValue: symbol) ?? .other, size: size, maximumScale: maximumScale)
    }

    var body: some View {
        let side = min(size, maximumSize)
        name.path
            .applying(CGAffineTransform(scaleX: side / 24, y: side / 24))
            .stroke(style: StrokeStyle(lineWidth: 1.5 * side / 24, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

#Preview("Icons") {
    LazyVGrid(columns: Array(repeating: GridItem(), count: 5), spacing: 24) {
        ForEach(IconName.allCases, id: \.self) { name in
            VStack {
                Icon(name, size: 32)
                Text(name.rawValue).typeStyle(.small)
            }
        }
    }
    .padding()
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
