import SwiftUI

/// Everything on the lit side of a moon's terminator, reaching well outside the disc so
/// that softening it never dims the edge of the sphere. Clip it to the disc.
struct PhaseShape: Shape {
    /// The share of the face that is lit, filling from the right.
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let bulge = radius * (1 - 2 * min(max(progress, 0), 1))
        let far = radius * 3
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.midY - far))
        path.addLine(to: CGPoint(x: rect.midX + far, y: rect.midY - far))
        path.addLine(to: CGPoint(x: rect.midX + far, y: rect.midY + far))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY + far))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.midY + radius))
        // Half an ellipse from pole to pole. Sampled, because it can bulge either way.
        for step in 1...48 {
            let angle = Double.pi * Double(step) / 48
            path.addLine(to: CGPoint(x: rect.midX + bulge * sin(angle), y: rect.midY + radius * cos(angle)))
        }
        path.closeSubpath()
        return path
    }
}

/// The light a sphere throws around itself: tight and bright at the edge, then a long fall to nothing.
struct Halo: View {
    var color: Pigment
    var diameter: CGFloat
    /// How far past the edge it reaches, in diameters.
    var reach: CGFloat
    var strength: Double

    var body: some View {
        let outer = diameter / 2 + diameter * reach
        let edge = diameter / 2 / outer
        Circle()
            .fill(RadialGradient(stops: stops(edge: edge), center: .center, startRadius: 0, endRadius: outer))
            .frame(width: outer * 2, height: outer * 2)
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
    }

    private func stops(edge: CGFloat) -> [Gradient.Stop] {
        [Gradient.Stop(color: color.opacity(min(strength, 1)).color, location: 0),
         Gradient.Stop(color: color.opacity(min(strength, 1)).color, location: edge * 0.98)]
            + (0...16).map { step in
                let t = Double(step) / 16
                let level = strength * (0.62 * exp(-9 * t) + 0.38 * pow(1 - t, 2.2)) * (1 - pow(t, 6))
                return Gradient.Stop(color: color.opacity(min(level, 1)).color, location: edge + (1 - edge) * t)
            }
    }
}

/// The streaming light seen around the sun when something stands in front of it.
struct Corona: View {
    var temperature: Temperature
    var diameter: CGFloat
    var strength: Double

    var body: some View {
        let side = diameter * 3
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = diameter / 2
            context.blendMode = .plusLighter
            var random = Xorshift(seed: 0x2545_F491_4F6C_DD1D)
            // Many hair-thin rays, each almost invisible. Together they read as one soft
            // light with a grain to it, longest along one axis as the real one is.
            for _ in 0..<900 {
                let angle = random.next() * 2 * .pi
                let axis = pow(abs(cos(angle + 0.42)), 2.4)
                let length = radius * (0.16 + (0.35 + 1.15 * axis) * pow(random.next(), 2.2))
                let direction = CGVector(dx: cos(angle), dy: sin(angle))
                let start = CGPoint(x: center.x + direction.dx * radius * 0.96, y: center.y + direction.dy * radius * 0.96)
                let end = CGPoint(x: center.x + direction.dx * (radius + length), y: center.y + direction.dy * (radius + length))
                var ray = Path()
                ray.move(to: start)
                ray.addLine(to: end)
                let level = strength * (0.05 + 0.11 * random.next())
                context.stroke(ray, with: .linearGradient(
                    Gradient(stops: [.init(color: temperature.face.opacity(level).color, location: 0),
                                     .init(color: temperature.glow.opacity(level * 0.4).color, location: 0.4),
                                     .init(color: .clear, location: 1)]),
                    startPoint: start, endPoint: end), lineWidth: radius * (0.008 + 0.03 * random.next()))
            }
        }
        .frame(width: side, height: side)
        .blur(radius: diameter * 0.006)
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
    }
}
