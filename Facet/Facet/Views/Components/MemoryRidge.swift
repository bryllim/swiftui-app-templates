import SwiftUI

/// Words remembered, day by day, as the ridge of a cut stone. The weeks already gone are solid. The weeks to come, if
/// nothing more were reviewed, are only its outline.
struct MemoryRidge: View {
    var curve: MemoryCurve
    /// The day under the light.
    var index: Int

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        Ridge(words: curve.words, today: curve.today - curve.first, light: CGFloat(index))
            .animation(environment.motion(Motion.settle), value: index)
            .accessibilityHidden(true)
    }

    private struct Ridge: View, Animatable {
        var words: [Double]
        var today: Int
        var light: CGFloat

        @Environment(\.palette) private var palette

        nonisolated var animatableData: CGFloat {
            get { light }
            set { light = newValue }
        }

        var body: some View {
            Canvas { context, size in
                let most = max(words.max() ?? 0, 4) * 1.04, room = size.height - 14
                func point(_ day: Int) -> CGPoint {
                    let day = min(max(day, 0), words.count - 1)
                    return CGPoint(x: size.width * CGFloat(day) / CGFloat(words.count - 1), y: 14 + room * (1 - words[day] / most))
                }
                let rock = RidgeFaces(days: words.count, today: today, floor: size.height, point: point)
                for face in rock.faces { draw(face, in: &context) }
                let ridge = { (days: ClosedRange<Int>) in Path { $0.addLines(days.map(point)) } }
                context.stroke(ridge(0...today), with: .linearGradient(
                    Gradient(colors: [palette.text.opacity(0.45).color, palette.text.color]), startPoint: .zero, endPoint: point(today)),
                    style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                context.stroke(ridge(today...(words.count - 1)), with: .color(palette.outline.color), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                marker(point, size, &context)
            }
        }

        private func draw(_ face: RidgeFaces.Face, in context: inout GraphicsContext) {
            let shape = Path { $0.addLines(face.corners); $0.closeSubpath() }, box = shape.boundingRect
            let lit = max(0, 1 - abs(light - face.day) / 9)
            guard face.isPast else {
                return context.stroke(shape, with: .color(palette.hairline.opacity(0.6 + lit).color), lineWidth: 0.5)
            }
            // A polished face is never one flat tone: it shows a little of the room, brighter towards the light.
            context.fill(shape, with: .linearGradient(Gradient(colors: [tone(face.facing + 0.1, lit: lit).color, tone(face.facing * 0.62, lit: lit).color]),
                                                      startPoint: box.origin, endPoint: CGPoint(x: box.maxX, y: box.maxY)))
            context.stroke(shape, with: .color(palette.edge.opacity(palette.isDark ? 0.1 + 0.22 * lit : 0.5).color), lineWidth: 0.5)
            // A thin flash where a bright face under the light ends.
            guard face.facing > 0.62, lit > 0.2, face.corners.count > 2 else { return }
            var inside = context
            inside.clip(to: shape)
            inside.opacity = lit * 0.7
            let (from, to) = (face.corners[1], face.corners[2])
            inside.addFilter(.blur(radius: 1.5))
            inside.stroke(Path { $0.addLines([from, CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)]) },
                          with: .linearGradient(Gradient(colors: Pigment.spectrum.map(\.color)), startPoint: CGPoint(x: from.x - 5, y: from.y), endPoint: CGPoint(x: from.x + 5, y: from.y + 5)), lineWidth: 7)
        }

        private func tone(_ facing: Double, lit: CGFloat) -> Pigment {
            let facing = min(max(facing, 0), 1)
            let (shade, bright) = palette.isDark ? (Pigment(0x08080A), Pigment(0x6A6A74)) : (Pigment(0x74747E), Pigment(0xF2F2F6))
            let (litShade, litBright) = palette.isDark ? (Pigment(0x24242A), Pigment(0xFFFFFF)) : (Pigment(0x111114), Pigment(0xD8D8DF))
            return shade.mixed(with: bright, by: facing).mixed(with: litShade.mixed(with: litBright, by: facing), by: lit)
        }

        /// Where the finger is: a line down from the ridge and a small lozenge on it.
        private func marker(_ point: (Int) -> CGPoint, _ size: CGSize, _ context: inout GraphicsContext) {
            let low = point(Int(light.rounded(.down))), high = point(Int(light.rounded(.up))), part = light - light.rounded(.down)
            let at = CGPoint(x: low.x + (high.x - low.x) * part, y: low.y + (high.y - low.y) * part)
            context.fill(Path(CGRect(x: at.x - 0.5, y: at.y, width: 1, height: size.height - at.y)), with: .linearGradient(
                Gradient(colors: [palette.text.color, palette.text.opacity(0).color]), startPoint: at, endPoint: CGPoint(x: at.x, y: size.height)))
            let half: CGFloat = 5.5
            let lozenge = Path { path in
                path.addLines([CGPoint(x: at.x, y: at.y - half), CGPoint(x: at.x + half, y: at.y), CGPoint(x: at.x, y: at.y + half), CGPoint(x: at.x - half, y: at.y)])
                path.closeSubpath()
            }
            context.stroke(lozenge, with: .color(palette.ground.color), lineWidth: 4)
            context.fill(lozenge, with: .color(palette.text.color))
        }
    }
}

/// The faces of the rock under the curve. Three rows of points, each standing out from the page by a little more or
/// less, joined in triangles; how bright a triangle is follows from which way it leans.
private struct RidgeFaces {
    struct Face {
        var corners: [CGPoint]
        /// 0 turned from the light, 1 turned to it.
        var facing: Double
        /// The day it stands under.
        var day: CGFloat
        var isPast: Bool
    }

    private(set) var faces: [Face] = []

    private struct Node {
        var at: CGPoint
        var depth: Double
    }

    init(days: Int, today: Int, floor: CGFloat, point: (Int) -> CGPoint) {
        let stride = 6, columns = (days - 1) / stride
        var chance = Xorshift(seed: 41)
        for _ in 0..<6 { _ = chance.next() }
        let width = point(stride).x
        // The first, last and present day keep their places, or the rock would not end where the curve does.
        let isFixed = { (column: Int) in column == 0 || column == columns || column * stride == today }
        let rows = [0.0, 0.36, 0.7, 1.0].enumerated().map { row, share in
            (0...columns).map { column -> Node in
                let top = point(column * stride), sway = isFixed(column) ? 0 : (chance.next() - 0.5) * 0.7, drop = row == 0 || row == 3 ? 0 : (chance.next() - 0.5) * 0.2
                return Node(at: CGPoint(x: top.x + (row == 0 ? 0 : width * sway), y: top.y + (floor - top.y) * (share + drop)),
                            depth: row == 0 ? 0 : (0.35 + chance.next() * 0.9) * Double(width))
            }
        }
        for row in 0..<3 {
            for column in 0..<columns {
                let (a, b, c, d) = (rows[row][column], rows[row][column + 1], rows[row + 1][column + 1], rows[row + 1][column])
                // Along the curve itself every day is a corner, so that the rock fits it exactly.
                let edge = row == 0 ? (column * stride...(column + 1) * stride).map(point) : [a.at, b.at]
                let isPast = (column + 1) * stride <= today, day = CGFloat(column * stride)
                if (row + column) % 2 == 0 {
                    faces.append(Face(corners: edge + [d.at], facing: Self.facing(a, b, d), day: day + 2, isPast: isPast))
                    faces.append(Face(corners: [b.at, c.at, d.at], facing: Self.facing(b, c, d), day: day + 4, isPast: isPast))
                } else {
                    faces.append(Face(corners: edge + [c.at], facing: Self.facing(a, b, c), day: day + 4, isPast: isPast))
                    faces.append(Face(corners: [a.at, c.at, d.at], facing: Self.facing(a, c, d), day: day + 2, isPast: isPast))
                }
            }
        }
    }

    /// The light is up, to the left and in front.
    private static func facing(_ a: Node, _ b: Node, _ c: Node) -> Double {
        let u = SIMD3(Double(b.at.x - a.at.x), Double(b.at.y - a.at.y), b.depth - a.depth), v = SIMD3(Double(c.at.x - a.at.x), Double(c.at.y - a.at.y), c.depth - a.depth)
        var normal = SIMD3(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x)
        let length = (normal * normal).sum().squareRoot()
        guard length > 0 else { return 0 }
        normal *= (normal.z < 0 ? -1 : 1) / length
        let light = SIMD3(-0.62, -0.42, 0.66)
        return pow(max(0, (normal * light).sum()), 1.35)
    }
}

/// Lets a chart be read day by day with a finger, or with VoiceOver's up and down.
struct Scrubbed: ViewModifier {
    var name: String
    var count: Int
    /// The day it goes back to.
    var rest: Int
    /// Days stand at the ends of the chart as well as between them, or each has a place of its own.
    var isLine: Bool
    @Binding var index: Int?
    var spoken: (Int) -> String

    @Environment(\.haptics) private var haptics
    @State private var width: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .contentShape(.rect)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .onSidewaysDrag { drag in
                let share = drag.location.x / max(width, 1), place = isLine ? (share * CGFloat(count - 1)).rounded() : (share * CGFloat(count)).rounded(.down)
                let next = min(max(Int(place), 0), count - 1)
                guard next != index else { return }
                haptics?.tick()
                index = next
            } ended: { _ in index = nil }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(name)
            .accessibilityValue(spoken(index ?? rest))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: index = min((index ?? rest) + 1, count - 1)
                case .decrement: index = max((index ?? rest) - 1, 0)
                @unknown default: break
                }
            }
    }
}
