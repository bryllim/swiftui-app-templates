import SwiftUI

/// The app's navigation: the near edge of one more ring, too large to see whole. Its lamp and its index
/// stand over the screen that is up, and the scale under them gears round as they move.
struct NavArc: View {
    @Binding var tab: AppTab

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @ScaledMetric(relativeTo: .body) private var textSize: CGFloat = 17

    /// How much of the ring shows above the safe area, at the middle.
    static let face: CGFloat = 60
    /// Room above it for its shadow.
    static let headroom: CGFloat = 40

    var body: some View {
        ArcDrawing(position: Double(tab.rawValue), palette: palette, textSize: min(textSize, 23))
            .overlay {
                HStack(spacing: 0) {
                    ForEach(AppTab.allCases) { choice in
                        Button { select(choice) } label: { Color.clear.contentShape(.rect) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.title)
                            .accessibilityAddTraits(choice == tab ? [.isSelected] : [])
                    }
                }
                .padding(.top, Self.headroom)
            }
            .animation(environment.motion(Motion.settle), value: tab)
            .accessibilityElement(children: .contain)
    }

    private func select(_ choice: AppTab) {
        guard choice != tab else { return }
        haptics?.click()
        withAnimation(environment.motion(Motion.settle)) { tab = choice }
    }
}

/// Everything here follows one number, so the drawing is asked again for every step of the way.
private struct ArcDrawing: View, @preconcurrency Animatable {
    var position: Double
    var palette: Palette
    var textSize: CGFloat

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    private struct Ring {
        var centre: CGPoint
        var radius: CGFloat
        /// The angle between two words.
        var step: Double

        /// - Parameter angle: From straight up, clockwise.
        func point(_ angle: Double, _ depth: CGFloat) -> CGPoint {
            CGPoint(x: centre.x + (radius - depth) * sin(angle), y: centre.y - (radius - depth) * cos(angle))
        }
    }

    var body: some View {
        Canvas { context, size in
            let radius = size.width * 1.6
            let ring = Ring(centre: CGPoint(x: size.width / 2, y: radius + NavArc.headroom), radius: radius, step: Double(size.width * 0.3 / radius))
            let lamp = (position - 1) * ring.step
            face(&context, ring, lamp, size)
            scale(&context, ring, lamp)
            words(&context, ring)
        }
    }

    private func disc(_ ring: Ring, _ depth: CGFloat) -> Path {
        let radius = ring.radius - depth
        return Path(ellipseIn: CGRect(x: ring.centre.x - radius, y: ring.centre.y - radius, width: radius * 2, height: radius * 2))
    }

    private func face(_ context: inout GraphicsContext, _ ring: Ring, _ lamp: Double, _ size: CGSize) {
        // The shadow it throws on what passes under it.
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: .black.opacity(palette.isDark ? 0.9 : 0.2), radius: palette.isDark ? 14 : 12, y: palette.isDark ? -2 : -1))
            layer.fill(disc(ring, 0), with: .color(palette.metalMiddle.color))
        }
        // The bevel, then the turned face inside it.
        context.fill(disc(ring, 0), with: around(ring, lamp, [(0, palette.metalLight), (0.5, palette.metalMiddle.mixed(with: palette.metalLight, by: 0.6)), (1, palette.metalMiddle)], width: 0.5))
        context.fill(disc(ring, 0), with: around(ring, lamp, [(0, palette.metalEdge.opacity(palette.isDark ? 0.95 : 1)), (0.4, palette.metalEdge.opacity(palette.isDark ? 0.4 : 0.8)), (1, palette.metalEdge.opacity(palette.isDark ? 0.16 : 0.5))], width: 0.34))
        let edge = 2.5
        context.fill(disc(ring, edge), with: .radialGradient(
            Gradient(stops: [.init(color: palette.ground.color, location: 0), .init(color: palette.metalShade.color, location: 0.32),
                             .init(color: palette.metalMiddle.color, location: 0.72), .init(color: palette.metalLight.color, location: 1)]),
            center: ring.centre, startRadius: ring.radius - 116, endRadius: ring.radius - edge))
        // Turned metal throws the lamp back as a streak across the grain, brightest at its middle.
        context.fill(disc(ring, edge), with: around(ring, lamp, [(0, Pigment(0xFFFFFF, alpha: palette.isDark ? 0.17 : 0.75)), (0.35, Pigment(0xFFFFFF, alpha: palette.isDark ? 0.075 : 0.4)), (1, Pigment(0xFFFFFF, alpha: 0))], width: 0.17))
        // Where the bevel meets the face.
        context.stroke(disc(ring, edge), with: .color(.black.opacity(palette.isDark ? 0.55 : 0.16)), lineWidth: 0.6)
    }

    /// A colour that changes with the angle from the lamp.
    private func around(_ ring: Ring, _ lamp: Double, _ stops: [(Double, Pigment)], width: Double) -> GraphicsContext.Shading {
        // A turn starts at three o'clock, so straight up is three quarters of the way round.
        let middle = 0.75 + lamp / (2 * .pi), reach = width / (2 * .pi)
        let before = stops.reversed().map { Gradient.Stop(color: $0.1.color, location: middle - $0.0 * reach) }
        let after = stops.map { Gradient.Stop(color: $0.1.color, location: middle + $0.0 * reach) }
        return .conicGradient(Gradient(stops: before + after), center: ring.centre, angle: .zero)
    }

    private func scale(_ context: inout GraphicsContext, _ ring: Ring, _ lamp: Double) {
        let spacing = ring.step / 18
        // Gears the other way, so the scale passes the index as it would on a real dial.
        let turned = -lamp * 0.5, reach = Int((0.42 / spacing).rounded())
        for index in -reach...reach {
            let angle = Double(index) * spacing + turned
            let length: CGFloat = index % 6 == 0 ? 11 : (index % 3 == 0 ? 7.5 : 5)
            let near = exp(-pow((angle - lamp) / 0.075, 2))
            var line = Path()
            line.move(to: ring.point(angle, 6))
            line.addLine(to: ring.point(angle, 6 + length))
            // Each mark is a groove: dark, with one wall that catches the light.
            context.stroke(line.applying(CGAffineTransform(translationX: 0.7, y: 0.5)),
                           with: .color(palette.metalEdge.opacity(palette.isDark ? 0.08 : 0.9).color), lineWidth: 0.9)
            context.stroke(line, with: .color(palette.text.opacity(0.3 + 0.55 * near).color), lineWidth: 0.9)
        }
        var index = Path()
        index.move(to: ring.point(lamp, 11))
        index.addLine(to: ring.point(lamp - 0.0085, -1))
        index.addLine(to: ring.point(lamp + 0.0085, -1))
        index.closeSubpath()
        context.fill(index, with: .color(palette.text.color))
    }

    private func words(_ context: inout GraphicsContext, _ ring: Ring) {
        for tab in AppTab.allCases {
            let near = max(1 - abs(position - Double(tab.rawValue)), 0), angle = Double(tab.rawValue - 1) * ring.step
            let word = context.resolve(Text(tab.title).font(Font(Typeface.medium.font(size: textSize))).foregroundStyle(palette.text.opacity(0.64 + 0.36 * near).color))
            var copy = context
            let place = ring.point(angle, 34)
            copy.translateBy(x: place.x, y: place.y)
            copy.rotate(by: .radians(angle))
            copy.draw(word, at: .zero, anchor: .center)
        }
    }
}

#Preview("Dark") {
    @Previewable @State var tab = AppTab.now
    ZStack(alignment: .bottom) {
        Palette.dark.ground.color
        NavArc(tab: $tab).frame(height: NavArc.face + 34)
    }
    .ignoresSafeArea()
}

#Preview("Light") {
    @Previewable @State var tab = AppTab.plan
    ZStack(alignment: .bottom) {
        Palette.light.ground.color
        NavArc(tab: $tab).frame(height: NavArc.face + 34)
    }
    .environment(\.palette, .light)
    .ignoresSafeArea()
}
