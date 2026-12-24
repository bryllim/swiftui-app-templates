import SwiftUI

/// Draws round metal parts the way a lathe makes them: a profile, spun about an axis.
///
/// The profile is a list of bands from the rim inwards. Each band is a flat, a bevel or a wall, and is shaded by
/// asking the `Studio` what it reflects at every angle around the axis. Nothing is a picture of a highlight, so a
/// part can be tilted, turned or lit from anywhere and stays right.
struct Lathe {
    struct Band {
        /// Outer and inner edge: distance from the axis and height towards the viewer. 1 is the part's radius.
        let outer: Double, inner: Double
        let outerHeight: Double, innerHeight: Double
        var finish: Studio.Finish = .polished
        /// How much light the surface gives back. Below 1 for blackened or shadowed metal.
        var albedo = 1.0

        /// Positive when the surface leans outwards, away from the axis.
        var lean: Double {
            let run = outer - inner, rise = innerHeight - outerHeight
            return rise / max((run * run + rise * rise).squareRoot(), 1e-9)
        }
    }

    let bands: [Band]
    let center: CGPoint
    let radius: Double
    /// Where the front of the part points. (0, 0) faces the viewer; components are sines, so 0.3 is about 17°.
    var tilt = CGVector.zero
    let studio: Studio
    /// More for large parts, fewer for small ones, where nobody can see the difference.
    var samples = 72

    private var facing: Double { max(1 - tilt.dx * tilt.dx - tilt.dy * tilt.dy, 0.01).squareRoot() }

    /// Turns the circle of radius 1 at `height` on the axis into the ellipse seen on screen.
    func transform(height: Double) -> CGAffineTransform {
        let angle = atan2(tilt.dy, tilt.dx)
        return CGAffineTransform(translationX: center.x + tilt.dx * height * radius, y: center.y + tilt.dy * height * radius)
            .rotated(by: angle).scaledBy(x: facing * radius, y: radius).rotated(by: -angle)
    }

    func disc(_ size: Double, height: Double) -> Path {
        Path(ellipseIn: CGRect(x: -size, y: -size, width: size * 2, height: size * 2)).applying(transform(height: height))
    }

    /// Puts a normal given in the part's own space into the room.
    private func turned(_ local: Direction) -> Direction {
        // A small rotation taking the axis (0, 0, 1) onto the tilted one.
        let (tx, ty) = (tilt.dx, tilt.dy)
        let z = facing
        let k = 1 / (1 + z)
        return Direction(
            local.x * (1 - tx * tx * k) - local.y * tx * ty * k + local.z * tx,
            -local.x * tx * ty * k + local.y * (1 - ty * ty * k) + local.z * ty,
            -local.x * tx - local.y * ty + local.z * z
        ).unit
    }

    func light(angle: Double, lean: Double, finish: Studio.Finish) -> Double {
        let (x, y) = (cos(angle), sin(angle))
        let up = max(1 - lean * lean, 0).squareRoot()
        return studio.brightness(normal: turned(Direction(x * lean, y * lean, up)),
                                 across: turned(Direction(x * up, y * up, -lean)), finish: finish)
    }

    func gradient(lean: Double, finish: Studio.Finish, albedo: Double) -> Gradient {
        Gradient(colors: (0...samples).map { index in
            studio.color(light(angle: Double(index % samples) / Double(samples) * 2 * .pi, lean: lean, finish: finish), albedo: albedo)
        })
    }

    // MARK: Drawing

    /// Draws the face. Bands that step down clip everything inside them, so a recess hides what is behind its lip.
    /// `detail` is called after each band, still inside its clip, to engrave or light it.
    func drawFace(in context: inout GraphicsContext, detail: (Int, inout GraphicsContext) -> Void = { _, _ in }) {
        for (index, band) in bands.enumerated() {
            let edge = disc(band.outer, height: band.outerHeight)
            if band.innerHeight < band.outerHeight - 1e-6 { context.clip(to: edge) }
            var layer = context
            layer.concatenate(transform(height: band.outerHeight))
            layer.fill(Path(ellipseIn: CGRect(x: -band.outer, y: -band.outer, width: band.outer * 2, height: band.outer * 2)),
                       with: .conicGradient(gradient(lean: band.lean, finish: band.finish, albedo: band.albedo), center: .zero))
            detail(index, &context)
        }
    }

    /// The outside wall, seen only when the part is tilted. Knurled, so a slow turn can be read on it.
    func drawWall(in context: inout GraphicsContext, depth: Double, turn: Double, knurls: Int) {
        let length = (tilt.dx * tilt.dx + tilt.dy * tilt.dy).squareRoot()
        guard length > 0.01, let rim = bands.first else { return }
        let top = rim.outerHeight, angle = atan2(tilt.dy, tilt.dx)
        var body = Path()
        // Close steps rather than a hull: the join is hidden and any tilt works.
        for step in 0...24 { body.addPath(disc(rim.outer, height: top - depth * Double(step) / 24)) }
        // The visible half of the wall faces away from the tilt.
        let stops = (0...24).map { step -> Gradient.Stop in
            let side = -1 + Double(step) / 12
            let around = angle + .pi + asin(min(max(side, -1), 1))
            return Gradient.Stop(color: studio.color(light(angle: around, lean: 1, finish: .satin), albedo: 0.8), location: (side + 1) / 2)
        }
        let across = CGVector(dx: -sin(angle + .pi), dy: cos(angle + .pi))
        let reach = rim.outer * radius
        context.fill(body, with: .linearGradient(
            Gradient(stops: stops), startPoint: CGPoint(x: center.x - across.dx * reach, y: center.y - across.dy * reach),
            endPoint: CGPoint(x: center.x + across.dx * reach, y: center.y + across.dy * reach)
        ))
        guard knurls > 0 else { return }
        var cuts = Path()
        for index in 0..<knurls {
            let around = turn + Double(index) / Double(knurls) * 2 * .pi
            guard cos(around - angle) < -0.08 else { continue }
            let point = CGPoint(x: cos(around) * rim.outer, y: sin(around) * rim.outer)
            cuts.move(to: point.applying(transform(height: top - depth * 0.16)))
            cuts.addLine(to: point.applying(transform(height: top - depth * 0.84)))
        }
        context.stroke(cuts, with: .color(.black.opacity(studio.isBright ? 0.28 : 0.55)), lineWidth: max(radius * 0.008, 0.5))
    }

    /// Fine rings left by the cutting tool. Their strength wanders, as it does when a real tool wears.
    func drawGrooves(in context: GraphicsContext, from inner: Double, to outer: Double, height: Double, strength: Double) {
        let pitch = 0.62 / radius
        guard outer - inner > pitch * 3 else { return }
        var layer = context
        layer.concatenate(transform(height: height))
        var seed = UInt64(inner * 9_973) &+ 17
        var size = inner + pitch, drift = 0.5
        while size < outer - pitch * 0.5 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let random = Double(seed >> 40) / Double(1 << 24)
            drift += (random - drift) * 0.7
            let ring = Path(ellipseIn: CGRect(x: -size, y: -size, width: size * 2, height: size * 2))
            let color: Color = drift > 0.5 ? .white : .black
            layer.stroke(ring, with: .color(color.opacity(strength * abs(drift - 0.5) * 2)), lineWidth: pitch * 0.8)
            size += pitch
        }
    }
}
