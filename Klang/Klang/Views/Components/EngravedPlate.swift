import SwiftUI

/// One plate of turned steel with a lift's records cut into it, a groove between each.
struct EngravedPlate: View {
    struct Line: Equatable {
        let title: String, detail: String, value: String, unit: String
    }

    let lines: [Line]
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                if index > 0 { groove }
                row(line)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 6)
        .modifier(Engraving())
        .background { SteelSheet(studio: palette.studio) }
    }

    private func row(_ line: Line) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(line.title).type(.strong)
                Text(line.detail).type(.label).opacity(palette.isBright ? 0.78 : 0.7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(line.value).font(TypeStyle.font(size: 34, isTabular: false)).tracking(-1.2)
                Text(line.unit).type(.label).opacity(palette.isBright ? 0.78 : 0.7)
            }
            .fixedSize()
        }
        .padding(.vertical, 15)
        .accessibilityElement(children: .combine)
    }

    private var groove: some View {
        VStack(spacing: 0) {
            Color.black.opacity(palette.isBright ? 0.3 : 0.7).frame(height: 1)
            Color.white.opacity(palette.isBright ? 0.85 : 0.11).frame(height: 1)
        }
        .padding(.horizontal, -20)
        .accessibilityHidden(true)
    }
}

/// Letters cut into metal: the wall on the lit side is in shadow, and the far lip catches the light.
private struct Engraving: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .foregroundStyle(palette.ink.color)
            .shadow(color: .white.opacity(palette.isBright ? 0.9 : 0.07), radius: 0, x: 0.5, y: 1)
            .shadow(color: .black.opacity(palette.isBright ? 0 : 0.8), radius: 0.5, x: -0.5, y: -1)
    }
}

/// A rolled sheet, slightly bowed, so the light in the room runs across it in one long band.
private struct SteelSheet: View {
    let studio: Studio

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: Self.margin, dy: Self.margin)
            let plate = Path(roundedRect: bounds, cornerRadius: 20, style: .continuous)
            var shadow = context
            shadow.addFilter(.blur(radius: 12))
            shadow.fill(plate.offsetBy(dx: 3, dy: 9), with: .color(.black.opacity(studio.isBright ? 0.16 : 0.55)))
            // The chamfer round the edge, then the face.
            context.fill(plate, with: .linearGradient(shine(from: -0.55, to: 0.55, albedo: 1), startPoint: bounds.origin,
                                                      endPoint: CGPoint(x: bounds.midX, y: bounds.maxY)))
            var face = context
            face.clip(to: Path(roundedRect: bounds.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 18.5, style: .continuous))
            face.fill(Path(bounds), with: .linearGradient(shine(from: -0.5, to: 0.12, albedo: studio.isBright ? 0.94 : 0.11),
                                                          startPoint: bounds.origin, endPoint: CGPoint(x: bounds.maxX, y: bounds.maxY)))
            if let grain = Grain.brushed {
                face.opacity = studio.isBright ? 0.1 : 0.08
                face.fill(Path(bounds), with: .tiledImage(grain, scale: 0.5))
            }
        }
        .padding(-Self.margin)
        .accessibilityHidden(true)
    }

    /// Room for the shadow.
    private static let margin: CGFloat = 36

    /// What the sheet reflects from its lit corner to the far one, as it turns away from the light.
    private func shine(from: Double, to: Double, albedo: Double) -> Gradient {
        Gradient(colors: (0...16).map { step in
            let bow = from + (to - from) * Double(step) / 16
            let normal = Direction(bow * 0.7, bow, 1).unit
            return studio.color(studio.brightness(normal: normal, across: Direction(1, 0, 0), finish: .satin), albedo: albedo)
        })
    }
}

#Preview("Engraved plate") {
    EngravedPlate(lines: [.init(title: "Heaviest set", detail: "6 June, 125 × 5", value: "125", unit: "kg"),
                          .init(title: "Best estimated max", detail: "6 June, 125 × 5", value: "145.8", unit: "kg")])
        .padding(24).frame(maxHeight: .infinity).background { Ground() }
}
