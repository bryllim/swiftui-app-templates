import SwiftUI

/// The upper half of a cut stone seen from the side: a flat table, sloping faces, and a thin girdle along the bottom.
/// It is the one control surface in the app, and is the navigation on some screens and the answers on another.
struct CrownGeometry {
    var size: CGSize
    var count: Int
    /// How far the table is set in from the girdle at each side.
    var slope: CGFloat = 22
    static let girdle: CGFloat = 5

    private var foot: CGFloat { size.height - Self.girdle }

    func top(_ line: Int) -> CGPoint {
        CGPoint(x: slope + (size.width - 2 * slope) * CGFloat(line) / CGFloat(count), y: 0)
    }

    func bottom(_ line: Int) -> CGPoint {
        CGPoint(x: size.width * CGFloat(line) / CGFloat(count), y: foot)
    }

    func face(_ index: Int) -> Path {
        Path { path in
            path.addLines([top(index), top(index + 1), bottom(index + 1), bottom(index)])
            path.closeSubpath()
        }
    }

    /// The narrow band under the faces, cut in at its lower corners.
    var band: Path {
        Path { path in
            path.addLines([CGPoint(x: 0, y: foot), CGPoint(x: size.width, y: foot),
                           CGPoint(x: size.width - 4, y: size.height), CGPoint(x: 4, y: size.height)])
            path.closeSubpath()
        }
    }

    var outline: Path {
        Path { path in
            path.addLines([top(0), top(count), bottom(count), CGPoint(x: size.width - 4, y: size.height),
                           CGPoint(x: 4, y: size.height), bottom(0)])
            path.closeSubpath()
        }
    }

    var edges: Path {
        Path { path in
            for line in 1..<max(count, 1) {
                path.move(to: top(line))
                path.addLine(to: bottom(line))
            }
        }
    }

    /// Middle of a face, where its words go.
    func middle(_ index: Int) -> CGFloat {
        (top(index).x + top(index + 1).x + bottom(index).x + bottom(index + 1).x) / 4
    }
}

/// The crown's faces, drawn. `light` is where the light is, counted in faces, and `strength` how strong it is.
struct CrownFaces: View, Animatable {
    var count: Int
    var light: CGFloat
    var strength: CGFloat

    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(light, strength) }
        set { (light, strength) = (newValue.first, newValue.second) }
    }

    var body: some View {
        Canvas { context, size in
            let crown = CrownGeometry(size: size, count: count)
            for index in 0..<count { draw(index, crown, &context) }
            context.fill(crown.band, with: .linearGradient(
                Gradient(colors: [palette.faceShade.mixed(with: palette.edge, by: palette.isDark ? 0.22 : 0.7).color, palette.faceShade.color]),
                startPoint: CGPoint(x: 0, y: size.height - CrownGeometry.girdle), endPoint: CGPoint(x: 0, y: size.height)))
            let edge = palette.isDark ? palette.edge.opacity(0.26) : palette.edge
            context.stroke(crown.edges, with: .linearGradient(
                Gradient(colors: [edge.color, edge.opacity(0.35).color]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)), lineWidth: 1)
            // The table catches the room's light along its front edge.
            context.stroke(Path { $0.addLines([crown.bottom(0), crown.top(0), crown.top(count), crown.bottom(count)]) }, with: .linearGradient(
                Gradient(colors: [palette.edge.opacity(palette.isDark ? 0.5 : 1).color, palette.edge.opacity(palette.isDark ? 0.1 : 0.6).color]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)), lineWidth: 1)
            context.stroke(Path { $0.addLines([crown.bottom(0), crown.bottom(count)]) },
                           with: .color(palette.edge.opacity(palette.isDark ? 0.34 : 1).color), lineWidth: 0.75)
        }
        .background { shadow }
        .accessibilityHidden(true)
    }

    private func draw(_ index: Int, _ crown: CrownGeometry, _ context: inout GraphicsContext) {
        let face = crown.face(index), across = CGFloat(index) / CGFloat(max(count - 1, 1))
        // Each face leans a little further from a light that is up and to the left.
        let facing = palette.isDark ? 0.34 - across * 0.2 : 0.62 - across * 0.62
        let lit = max(0, 1 - abs(light - CGFloat(index))) * strength
        let near = palette.faceShade.mixed(with: palette.faceLight, by: facing + lit * 0.6)
        let far = palette.faceShade.mixed(with: palette.faceLight, by: facing * 0.3 + lit * 0.25)
        let box = face.boundingRect
        context.fill(face, with: .linearGradient(Gradient(colors: [near.color, far.color]), startPoint: CGPoint(x: box.minX, y: 0),
                                                 endPoint: CGPoint(x: box.minX + box.width * 0.55, y: box.maxY)))
        guard lit > 0.01 else { return }
        var inside = context
        inside.clip(to: face)
        // Light entering through the top edge, and leaving low on the far side parted into its colours.
        inside.fill(face, with: .radialGradient(
            Gradient(colors: [palette.edge.opacity((palette.isDark ? 0.42 : 0.9) * lit).color, .clear]),
            center: CGPoint(x: box.midX - box.width * 0.16, y: -4), startRadius: 0, endRadius: box.width * 0.72))
        // A sliver along the edge it leaves by, no wider than a facet's own edge would throw.
        let high = crown.top(index + 1), low = crown.bottom(index + 1), width = box.width * 0.11
        inside.addFilter(.blur(radius: 1.2))
        inside.opacity = lit * (palette.isDark ? 0.62 : 0.55)
        inside.fill(Path { path in
            path.addLines([CGPoint(x: high.x + (low.x - high.x) * 0.34, y: low.y * 0.34), CGPoint(x: low.x, y: low.y), CGPoint(x: low.x - width, y: low.y)])
        }, with: .linearGradient(Gradient(colors: Pigment.spectrum.map(\.color)), startPoint: CGPoint(x: low.x - width, y: low.y), endPoint: CGPoint(x: low.x, y: low.y - 6)))
    }

    private var shadow: some View {
        GeometryReader { proxy in
            CrownGeometry(size: proxy.size, count: count).outline
                .fill(Pigment(0x000000, alpha: palette.isDark ? 0.9 : 0.2).color)
                .blur(radius: palette.isDark ? 18 : 14)
                .offset(y: 10)
        }
    }
}

/// The navigation: three faces, one of them lit.
struct NavCrown: View {
    @Binding var selection: AppTab

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    private var index: Int { AppTab.allCases.firstIndex(of: selection) ?? 0 }

    var body: some View {
        GeometryReader { proxy in
            let crown = CrownGeometry(size: proxy.size, count: AppTab.allCases.count)
            ZStack(alignment: .topLeading) {
                CrownFaces(count: crown.count, light: CGFloat(index), strength: 1)
                ForEach(Array(AppTab.allCases.enumerated()), id: \.element) { place, tab in
                    Button { choose(tab) } label: {
                        Text(tab.title).textStyle(.caption)
                            .foregroundStyle((tab == selection ? palette.text : palette.textQuiet).color)
                            // The largest that fits three words side by side. Holding a finger on one shows it larger.
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: proxy.size.width / CGFloat(crown.count) - 14, height: proxy.size.height)
                            .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityAddTraits(tab == selection ? .isSelected : [])
                    .accessibilityShowsLargeContentViewer { Text(tab.title) }
                    .position(x: crown.middle(place), y: (proxy.size.height - CrownGeometry.girdle) / 2)
                }
            }
        }
        .frame(maxWidth: 312)
        .frame(height: 54)
        .animation(environment.motion(Motion.light), value: selection)
        .padding(.bottom, Metrics.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func choose(_ tab: AppTab) {
        guard tab != selection else { return }
        haptics?.tick()
        withAnimation(environment.motion(Motion.focus)) { selection = tab }
    }
}
