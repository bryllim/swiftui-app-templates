import SwiftUI

/// The icon set: a 24-unit grid, one 1.5 stroke, square ends and corners. The app says things in words
/// where it can, so there are only as many of these as there are places a word will not fit.
/// To add one, paste SVG path data drawn on the same grid.
enum Icon: String, CaseIterable, Sendable {
    case back, close, plus, minus, check, search, bin, share

    var data: String {
        switch self {
        case .back: "M10 5 3 12l7 7M3.4 12H21"
        case .close: "M5 5l14 14M19 5 5 19"
        case .plus: "M12 5v14M5 12h14"
        case .minus: "M5 12h14"
        case .check: "M4 12.5 9.5 18 20 6.5"
        case .search: "M3.5 10.5a7 7 0 1 0 14 0a7 7 0 1 0-14 0M15.5 15.5 21 21"
        case .bin: "M3.5 6.5h17M9 6.5V3.5h6v3M5.5 6.5l1 14h11l1-14M10 10.5v6M14 10.5v6"
        case .share: "M12 15V3.4M7.5 7.8 12 3.3l4.5 4.5M8 11H4.5v9.5h15V11H16"
        }
    }

    /// Parsed once each. Icons are drawn many times a second while things move.
    private static let paths: [Icon: Path] = Dictionary(uniqueKeysWithValues: allCases.map { ($0, SVGPath.parse($0.data)) })

    var path: Path { Self.paths[self] ?? Path() }
}

struct IconShape: Shape {
    let icon: Icon

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        return icon.path.applying(CGAffineTransform(translationX: rect.midX - 12 * scale, y: rect.midY - 12 * scale).scaledBy(x: scale, y: scale))
    }
}

struct IconView: View {
    let icon: Icon
    @ScaledMetric private var size: Double
    @Environment(\.isStandIn) private var isStandIn

    init(_ icon: Icon, size: Double = 24) {
        self.icon = icon
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        let side = min(size, 40)
        IconShape(icon: icon)
            // The line keeps its weight whatever the size, so a small icon sits with a large one.
            .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .butt, lineJoin: .miter))
            .frame(width: side, height: side)
            .opacity(isStandIn ? 0 : 1)
            .accessibilityHidden(true)
    }
}

#Preview("Icons") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 70))], spacing: 24) {
        ForEach(Icon.allCases, id: \.self) { icon in
            VStack(spacing: 8) {
                IconView(icon, size: 30)
                Text(icon.rawValue).type(.label)
            }
        }
    }
    .foregroundStyle(.type)
    .padding()
    .background(.ground)
}
