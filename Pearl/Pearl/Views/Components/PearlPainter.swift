import SwiftUI

/// Draws one lit pearl into a canvas.
struct PearlPainter {
    let light: PearlLight
    let isDark: Bool
    var isResting = true

    private var shade: PearlShade { PearlShade(light: light, isDark: isDark) }

    func draw(in context: GraphicsContext, centre: CGPoint, radius: CGFloat) {
        if isResting { ground(context, centre, radius) }
        // Clipped once, from outside: clipping each part would leave a seam round the edge.
        var context = context
        context.clip(to: disc(centre, radius))
        context.drawLayer { layer in
            body(layer, centre, radius)
            room(layer, centre, radius)
            film(layer, centre, radius)
            limb(layer, centre, radius)
            bounce(layer, centre, radius)
            rim(layer, centre, radius)
            highlight(layer, centre, radius)
        }
    }

    // MARK: Body

    private func body(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        // One band every couple of points, softened by a blur as wide as a band.
        let count = min(max(Int(radius / 2.2), 18), 64)
        var context = context
        context.addFilter(.blur(radius: radius * 2.2 / CGFloat(count)))
        context.drawLayer { layer in
            layer.fill(disc(centre, radius * 1.3), with: .color(shade.colour(facing: -1)))
            for step in 1...count {
                let facing = -1 + 2 * Double(step) / Double(count)
                let cap = SphereCap(axis: light.direction, facing: facing)
                layer.fill(cap.path(centre: centre, radius: radius), with: .color(shade.colour(facing: facing)), style: FillStyle(eoFill: true))
            }
        }
    }

    /// In a white room the ceiling catches the top of the dark side, which keeps it round.
    private func room(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        guard !isDark else { return }
        var context = context
        context.blendMode = .screen
        context.fill(disc(centre, radius * 1.3), with: .radialGradient(
            Gradient(stops: Self.falloff.map {
                .init(color: Color(.sRGB, red: 0.95, green: 0.97, blue: 1, opacity: 0.2 * $0.strength), location: $0.place)
            }),
            center: CGPoint(x: centre.x - radius * 0.12, y: centre.y - radius * 0.5), startRadius: 0, endRadius: radius * 1.5
        ))
    }

    // MARK: Surface

    /// Thin layers split light by viewing angle: rings of colour that widen towards the edge,
    /// pulled round the ball by where the light is.
    private func film(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        guard light.film > 0.01 else { return }
        var context = context
        context.blendMode = .multiply
        let strength = min(light.film, 1.3) * (isDark ? 0.34 : 0.23)
        let direction = light.direction
        let lead = CGVector(dx: direction.x, dy: direction.y)
        let side = CGVector(dx: -direction.y, dy: direction.x)
        let blobs: [(CGVector, CGFloat, CGFloat, SIMD3<Double>)] = [
            (side, 0.72, 0.85, SIMD3(1, 0.74, 0.8)),
            (side, -0.72, 0.85, SIMD3(0.74, 0.96, 0.86)),
            (lead, -0.6, 0.95, SIMD3(0.74, 0.82, 1)),
            (lead, 0.95, 0.5, SIMD3(1, 0.88, 0.8))
        ]
        for (axis, distance, reach, tint) in blobs {
            let point = CGPoint(x: centre.x + axis.dx * distance * radius, y: centre.y + axis.dy * distance * radius)
            context.fill(disc(centre, radius * 1.3), with: .radialGradient(
                Gradient(stops: Self.falloff.map { stop in
                    let mix = strength * stop.strength
                    return .init(color: Color(srgb: SIMD3(1, 1, 1) + (tint - 1) * mix), location: stop.place)
                }),
                center: point, startRadius: 0, endRadius: radius * reach * 1.3
            ))
        }
        context.fill(disc(centre, radius * 1.3), with: .radialGradient(
            Gradient(stops: [
                .init(color: .white, location: 0.5),
                .init(color: Color(srgb: SIMD3(1, 1, 1) - SIMD3(0.02, 0.14, 0.08) * strength), location: 0.72),
                .init(color: Color(srgb: SIMD3(1, 1, 1) - SIMD3(0.18, 0.02, 0.1) * strength), location: 0.87),
                .init(color: Color(srgb: SIMD3(1, 1, 1) - SIMD3(0.12, 0.16, 0) * strength), location: 1)
            ]),
            center: centre, startRadius: 0, endRadius: radius
        ))
    }

    /// The surface turns away at the edge and gives back less.
    private func limb(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        var context = context
        context.blendMode = .multiply
        let edge = isDark ? 0.42 + light.rim * 0.9 * (1 - light.alarm) : 0.72
        context.fill(disc(centre, radius * 1.3), with: .radialGradient(
            Gradient(stops: [
                .init(color: .white, location: 0.6),
                .init(color: Color(white: 1 - (1 - edge) * 0.28), location: 0.86),
                .init(color: Color(white: edge), location: 1)
            ]),
            center: centre, startRadius: 0, endRadius: radius
        ))
    }

    // MARK: Added light

    /// What the floor sends back up.
    private func bounce(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        guard isResting else { return }
        let strength = (isDark ? 0.13 : 0.26) * min(light.key, 1)
        glowCaps(context, centre, radius, axis: SIMD3(0.12, 0.93, -0.5), from: 0.42, strength: strength, tint: SIMD3(0.86, 0.93, 1))
    }

    private func rim(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        guard light.rim > 0.01 else { return }
        let direction = light.direction
        let white = SIMD3(0.95, 0.98, 1.05)
        let red = SIMD3(1, 0.2, 0.18)
        glowCaps(
            context, centre, radius, axis: SIMD3(-direction.x * 0.8, -0.35 - light.alarm * 0.65, -0.62), from: 0.5 - 0.1 * light.alarm,
            strength: light.rim * (1.6 + 0.5 * light.alarm), tint: white + (red - white) * light.alarm
        )
    }

    /// A light that only grazes the ball, adding to what is there.
    private func glowCaps(
        _ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat,
        axis: SIMD3<Double>, from: Double, strength: Double, tint: SIMD3<Double>
    ) {
        // On a white ground red has to be laid over; added to what is there it would only wash out.
        let isLaidOver = light.alarm > 0.5 && !isDark
        var context = context
        context.blendMode = isLaidOver ? .normal : .plusLighter
        context.addFilter(.blur(radius: radius * 0.05))
        let unit = axis / (axis * axis).sum().squareRoot()
        let steps = 10
        context.drawLayer { layer in
            layer.blendMode = isLaidOver ? .normal : .plusLighter
            for step in 0..<steps {
                let facing = from + (1 - from) * Double(step) / Double(steps)
                let share = strength / Double(steps) * (1 + Double(step) * 0.2)
                layer.fill(
                    SphereCap(axis: unit, facing: facing).path(centre: centre, radius: radius),
                    with: .color(isLaidOver ? Color(srgb: tint * 0.85).opacity(min(share * 2, 1)) : Color(srgb: tint * share)), style: FillStyle(eoFill: true)
                )
            }
        }
    }

    /// The lamp itself, mirrored in the lacquer: a wide haze and, inside it, the lamp's own shape.
    private func highlight(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        // A mirrored light sits halfway between the light and the eye.
        let half = light.direction + SIMD3(0, 0, 1)
        let length = (half * half).sum().squareRoot()
        guard length > 0.2 else { return }
        let normal = half / length
        // Mirrors brighten towards grazing angles, but a lamp behind the pearl cannot be seen in it.
        let visible = min(max((light.direction.z + 0.75) / 0.7, 0), 1) * light.key * (1 - light.alarm * 0.8) * min(light.film * 5, 1)
        let point = CGPoint(x: centre.x + normal.x * radius, y: centre.y + normal.y * radius)

        var haze = context
        haze.blendMode = .screen
        haze.fill(disc(centre, radius * 1.3), with: .radialGradient(
            Gradient(stops: Self.falloff.map {
                .init(color: Color(white: 1, opacity: 0.62 * visible * $0.strength), location: $0.place)
            }),
            center: point, startRadius: 0, endRadius: radius * 0.72
        ))

        var lamp = context
        lamp.blendMode = .screen
        lamp.addFilter(.blur(radius: radius * 0.055))
        lamp.fill(
            SphereLamp(direction: light.direction, width: 0.36, height: 0.25).path(centre: centre, radius: radius),
            with: .color(Color(white: 1, opacity: 0.95 * visible))
        )
    }

    // MARK: Ground

    private func ground(_ context: GraphicsContext, _ centre: CGPoint, _ radius: CGFloat) {
        let floor = centre.y + radius
        func pool(_ width: CGFloat, _ height: CGFloat, y: CGFloat, blur: CGFloat, _ colour: Color) {
            var layer = context
            layer.addFilter(.blur(radius: blur * radius))
            let size = CGSize(width: width * radius, height: height * radius)
            layer.fill(
                Path(ellipseIn: CGRect(x: centre.x - size.width / 2, y: floor + y * radius - size.height / 2, width: size.width, height: size.height)),
                with: .color(colour)
            )
        }
        if isDark {
            let lit = light.key * (1 - light.alarm)
            pool(1.9, 0.22, y: 0.05, blur: 0.15, Color(white: 0.92, opacity: 0.16 * lit))
            // Past full strength the light spills into the air around the pearl.
            let halo = max(light.key - 1, 0) * 1.5
            context.fill(disc(centre, radius * 2), with: .radialGradient(
                Gradient(stops: Self.falloff.map {
                    .init(color: Color(.sRGB, red: 0.86, green: 0.9, blue: 1, opacity: halo * $0.strength), location: $0.place)
                }),
                center: centre, startRadius: radius * 0.7, endRadius: radius * 2
            ))
        } else {
            let away = -light.direction.x * 0.3
            var cast = context
            cast.translateBy(x: away * radius, y: 0)
            cast.addFilter(.blur(radius: 0.17 * radius))
            cast.fill(
                Path(ellipseIn: CGRect(x: centre.x - radius * 0.95, y: floor - radius * 0.1, width: radius * 1.9, height: radius * 0.32)),
                with: .color(Color(.sRGB, red: 0.2, green: 0.22, blue: 0.3, opacity: 0.26))
            )
            pool(0.8, 0.1, y: 0.0, blur: 0.05, Color(.sRGB, red: 0.08, green: 0.09, blue: 0.13, opacity: 0.55))
        }
    }

    // MARK: Parts

    /// A bell curve as gradient stops; a plain two-colour gradient shows its edge.
    private static let falloff: [(place: CGFloat, strength: Double)] = (0...10).map { step in
        let place = Double(step) / 10
        let bell = (exp(-place * place * 4.2) - exp(-4.2)) / (1 - exp(-4.2))
        return (CGFloat(place), bell)
    }

    private func disc(_ centre: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// The part of a unit ball that faces `axis` at least as squarely as `facing`, outlined from the front.
/// Fill it with the even-odd rule: seen from behind, a cap can be a ring.
private struct SphereCap {
    let axis: SIMD3<Double>
    let facing: Double

    func path(centre: CGPoint, radius: CGFloat) -> Path {
        // Blurring would eat into the edge of the ball, so whatever ends there ends a little outside.
        let outside = 1.3
        let flat = max((axis.x * axis.x + axis.y * axis.y).squareRoot(), 0.0001)
        let lean = atan2(axis.y, axis.x)
        let spread = max(1 - facing * facing, 0.000001).squareRoot()
        // The cap's own outline is a circle in space: `across` lies flat to the eye, `towards` tips nearer.
        let across = SIMD3(-sin(lean), cos(lean), 0)
        let towards = SIMD3(-axis.z * cos(lean), -axis.z * sin(lean), flat)
        func outline(_ turn: Double) -> SIMD2<Double> {
            let point = axis * facing + (across * cos(turn) + towards * sin(turn)) * spread
            return SIMD2(point.x, point.y)
        }
        func circle(_ size: Double) -> [SIMD2<Double>] {
            (0..<64).map { SIMD2(cos(Double($0) / 32 * .pi), sin(Double($0) / 32 * .pi)) * size }
        }
        // The outline is in front of the ball while sin(turn) is above this.
        let horizon = -axis.z * facing / (spread * flat)

        var loops: [[SIMD2<Double>]] = []
        if horizon >= 1 {
            // All of the outline is round the back: either everything in view is inside it or nothing is.
            if axis.z > facing { loops = [circle(outside)] }
        } else if horizon <= -1 {
            let loop = (0..<64).map { outline(Double($0) / 32 * .pi) }
            loops = axis.z > 0 ? [loop] : [loop, circle(outside)]
        } else {
            let start = asin(horizon)
            let front = (0...48).map { outline(start + (.pi - 2 * start) * Double($0) / 48) }
            let half = acos(min(max(facing / flat, -1), 1))
            let edge = (0...32).map { step -> SIMD2<Double> in
                let angle = lean - half + 2 * half * Double(step) / 32
                return SIMD2(cos(angle), sin(angle)) * outside
            }
            loops = [front + edge]
        }
        var path = Path()
        for loop in loops {
            path.addLines(loop.map { CGPoint(x: centre.x + $0.x * radius, y: centre.y + $0.y * radius) })
            path.closeSubpath()
        }
        return path
    }
}

/// A rounded rectangular lamp as a mirror ball shows it.
private struct SphereLamp {
    let direction: SIMD3<Double>
    let width: Double
    let height: Double

    func path(centre: CGPoint, radius: CGFloat) -> Path {
        let (u, v) = direction.perpendiculars
        let count = 48
        var path = Path()
        for step in 0..<count {
            let turn = Double(step) / Double(count) * 2 * .pi
            // A squircle, which is what a softbox with rounded corners looks like.
            let across = copysign(pow(abs(cos(turn)), 0.72), cos(turn)) * width
            let up = copysign(pow(abs(sin(turn)), 0.72), sin(turn)) * height
            let lamp = direction + u * across + v * up
            let unit = lamp / (lamp * lamp).sum().squareRoot()
            let half = unit + SIMD3(0, 0, 1)
            let normal = half / max((half * half).sum().squareRoot(), 0.0001)
            let place = CGPoint(x: centre.x + normal.x * radius, y: centre.y + normal.y * radius)
            if step == 0 { path.move(to: place) } else { path.addLine(to: place) }
        }
        path.closeSubpath()
        return path
    }
}

private extension SIMD3<Double> {
    /// Two directions at right angles to this one and to each other.
    var perpendiculars: (SIMD3<Double>, SIMD3<Double>) {
        let helper = abs(y) < 0.95 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let first = cross(helper, self)
        let u = first / (first * first).sum().squareRoot()
        return (u, cross(self, u))
    }

    private func cross(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> SIMD3<Double> {
        SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
    }
}

private extension Color {
    init(srgb value: SIMD3<Double>) {
        self.init(.sRGB, red: value.x, green: value.y, blue: value.z)
    }
}
