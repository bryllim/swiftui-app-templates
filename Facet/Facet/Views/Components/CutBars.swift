import SwiftUI

/// A row of step-cut stones, one to a day, each as tall as its number. Every chart in the app that counts by days is
/// made of these.
struct CutBars: View {
    var values: [Double]
    /// The day under light.
    var lit: Int
    /// One under each stone. Empty ones are left out.
    var labels: [String]
    /// One above each stone, or none at all.
    var captions: [String] = []
    var height: CGFloat = 46

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .caption2) private var line: CGFloat = 16

    private var gap: CGFloat { values.count > 8 ? 4 : 6 }
    private var lineHeight: CGFloat { min(line, 24) }

    var body: some View {
        VStack(spacing: 7) {
            Row(heights: AnimatableValues(shares), light: CGFloat(lit), gap: gap)
                .frame(height: height)
                .overlay { if !captions.isEmpty { GeometryReader { numbers(in: $0.size) } } }
                .padding(.top, captions.isEmpty ? 0 : lineHeight + 4)
            HStack(spacing: gap) {
                ForEach(labels.indices, id: \.self) { index in
                    text(labels[index], isLit: index == lit).frame(maxWidth: .infinity)
                }
            }
            .frame(height: lineHeight)
        }
        .animation(environment.motion(Motion.settle), value: values)
        .animation(environment.motion(Motion.settle), value: lit)
    }

    private var shares: [CGFloat] {
        // Past a handful, a day twice as full should not be twice as tall, or one busy day would flatten the others.
        let most = max(values.max() ?? 0, 4).squareRoot()
        return values.map { CGFloat($0.squareRoot() / most) }
    }

    private func numbers(in size: CGSize) -> some View {
        ForEach(captions.indices, id: \.self) { index in
            let box = CutBar.box(index, of: values.count, share: shares[index], gap: gap, in: size)
            text(captions[index], isLit: index == lit)
                .fixedSize()
                .contentTransition(.numericText())
                .position(x: box.midX, y: box.minY - lineHeight / 2 - 3)
        }
    }

    private func text(_ words: String, isLit: Bool) -> some View {
        Text(words).textStyle(.small).lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle((isLit ? palette.text : palette.textQuiet).color)
    }

    private struct Row: View, Animatable {
        var heights: AnimatableValues
        var light: CGFloat
        var gap: CGFloat

        @Environment(\.palette) private var palette

        nonisolated var animatableData: AnimatablePair<AnimatableValues, CGFloat> {
            get { AnimatablePair(heights, light) }
            set { (heights, light) = (newValue.first, newValue.second) }
        }

        var body: some View {
            Canvas { context, size in
                for (index, share) in heights.values.enumerated() {
                    let box = CutBar.box(index, of: heights.values.count, share: share, gap: gap, in: size)
                    CutBar(box: box, light: max(0, 1 - abs(light - CGFloat(index))), palette: palette).draw(in: &context)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// One step-cut stone seen from above: a flat table with a sloping face along each side and across each corner.
struct CutBar {
    var box: CGRect
    /// 0 in shade, 1 in full light.
    var light: CGFloat
    var palette: Palette

    /// Where the stone for one day stands. A day with nothing in it is a sliver.
    static func box(_ index: Int, of count: Int, share: CGFloat, gap: CGFloat, in size: CGSize) -> CGRect {
        let width = (size.width - gap * CGFloat(count - 1)) / CGFloat(max(count, 1)), least: CGFloat = 3
        // Anything at all has to be tall enough to have faces.
        let shortest = min(width * 0.36, 14), height = share <= 0 ? least : max(least, min(1, share * 8) * shortest + max(0, share - 0.125) / 0.875 * (size.height - shortest))
        return CGRect(x: CGFloat(index) * (width + gap), y: size.height - height, width: width, height: height)
    }

    func draw(in context: inout GraphicsContext) {
        guard box.height > 7 else {
            return context.fill(Path(box), with: .color(palette.hairline.opacity(1.8).color))
        }
        let cut = min(box.width * 0.2, box.height * 0.28, 7), step = min(box.width * 0.24, box.height * 0.32, 10)
        let outer = Self.corners(box, cut: cut), inner = Self.corners(box.insetBy(dx: step, dy: step), cut: cut * 0.62)
        // Clockwise from the top. The light is up and to the left, as it is everywhere.
        let facing: [Double] = [0.92, 0.5, 0.26, 0.08, 0.16, 0.4, 0.66, 1]
        for side in 0..<8 {
            let next = (side + 1) % 8
            let face = Path { $0.addLines([outer[side], outer[next], inner[next], inner[side]]); $0.closeSubpath() }
            context.fill(face, with: .color(tone(facing[side]).color))
        }
        let table = Path { $0.addLines(inner); $0.closeSubpath() }, top = table.boundingRect
        context.fill(table, with: .linearGradient(Gradient(colors: [tone(0.62).color, tone(0.2).color]),
                                                  startPoint: top.origin, endPoint: CGPoint(x: top.maxX, y: top.maxY)))
        // The far side of the stone, seen through the table.
        context.fill(Path { path in
            path.addLines([CGPoint(x: top.minX + top.width * 0.55, y: top.minY), CGPoint(x: top.maxX, y: top.minY),
                           CGPoint(x: top.maxX, y: top.minY + top.height * 0.3), CGPoint(x: top.minX, y: top.maxY - top.height * 0.12),
                           CGPoint(x: top.minX, y: top.maxY - top.height * 0.38)])
            path.closeSubpath()
        }.intersection(table), with: .color(tone(0.9).opacity(0.5).color))
        context.stroke(table, with: .color(palette.edge.opacity(palette.isDark ? 0.2 + 0.4 * light : 0.7).color), lineWidth: 0.5)
        flash(outer: outer, inner: inner, in: &context)
    }

    /// Where the light leaves again, parted into its colours along one bevel.
    private func flash(outer: [CGPoint], inner: [CGPoint], in context: inout GraphicsContext) {
        guard light > 0.01 else { return }
        var inside = context
        inside.opacity = light * 0.75
        inside.fill(Path { $0.addLines([outer[3], outer[4], inner[4], inner[3]]); $0.closeSubpath() },
                    with: .linearGradient(Gradient(colors: Pigment.spectrum.map(\.color)), startPoint: outer[4], endPoint: inner[3]))
    }

    /// What a face shows, from turned away to turned to the light.
    private func tone(_ facing: Double) -> Pigment {
        let (shade, bright) = palette.isDark ? (Pigment(0x1B1B1F), Pigment(0x5E5E66)) : (Pigment(0xA6A6AF), Pigment(0xEDEDF1))
        let (litShade, litBright) = palette.isDark ? (Pigment(0x6E6E78), Pigment(0xFFFFFF)) : (Pigment(0x0B0B0D), Pigment(0x8E8E98))
        return shade.mixed(with: bright, by: facing).mixed(with: litShade.mixed(with: litBright, by: facing), by: light)
    }

    /// The eight corners of a rectangle with its own corners cut off, clockwise from the left end of the top edge.
    private static func corners(_ r: CGRect, cut c: CGFloat) -> [CGPoint] {
        [CGPoint(x: r.minX + c, y: r.minY), CGPoint(x: r.maxX - c, y: r.minY), CGPoint(x: r.maxX, y: r.minY + c), CGPoint(x: r.maxX, y: r.maxY - c),
         CGPoint(x: r.maxX - c, y: r.maxY), CGPoint(x: r.minX + c, y: r.maxY), CGPoint(x: r.minX, y: r.maxY - c), CGPoint(x: r.minX, y: r.minY + c)]
    }
}

/// A row of numbers that moves together.
struct AnimatableValues: VectorArithmetic {
    var values: [CGFloat]

    init(_ values: [CGFloat]) { self.values = values }

    static var zero: AnimatableValues { AnimatableValues([]) }

    static func + (a: Self, b: Self) -> Self { zip(a, b, +) }
    static func - (a: Self, b: Self) -> Self { zip(a, b, -) }

    mutating func scale(by factor: Double) { values = values.map { $0 * factor } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + Double($1 * $1) } }

    /// `zero` has no length, so a missing number counts as nothing.
    private static func zip(_ a: Self, _ b: Self, _ join: (CGFloat, CGFloat) -> CGFloat) -> Self {
        AnimatableValues((0..<max(a.values.count, b.values.count)).map {
            join($0 < a.values.count ? a.values[$0] : 0, $0 < b.values.count ? b.values[$0] : 0)
        })
    }
}
