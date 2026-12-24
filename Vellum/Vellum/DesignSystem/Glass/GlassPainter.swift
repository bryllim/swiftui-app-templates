import Accelerate
import CoreGraphics
import Foundation

/// Draws one piece of glass into a pair of bitmaps. Nothing here touches the main thread.
struct GlassPainter {
    private let form: GlassForm
    private let optics: GlassOptics
    private let side: Int
    private let center: CGPoint
    /// Pixels from the centre to the edge of a plain circle.
    private let radius: Double

    /// The part of the picture's width that a plain circle's radius takes, and how far down its centre is.
    /// What's left over is for the shadow and the light under the glass.
    static let radius = 0.30
    static let middle = 0.47
    private static let angles = 72

    static func picture(_ recipe: GlassRecipe) -> GlassPicture? {
        GlassPainter(recipe).picture()
    }

    private init(_ recipe: GlassRecipe) {
        form = recipe.form
        optics = GlassOptics(
            field: AuraField(blend: recipe.blend, isDark: recipe.isDark), blend: recipe.blend, isDark: recipe.isDark,
            place: recipe.place, lightAngle: recipe.lightAngle, glow: recipe.form.glow
        )
        side = max(8, recipe.side)
        center = CGPoint(x: Double(side) * 0.5, y: Double(side) * Self.middle)
        radius = Double(side) * Self.radius
    }

    private func picture() -> GlassPicture? {
        guard let body = bitmap(), let shine = bitmap() else { return nil }
        shadow(in: body)
        GlassBody.draw(form, optics, center: center, radius: radius, into: body)
        if form.fold > 0.02 { crease(in: body) }
        rim(in: body)
        reflections(in: shine)
        guard let bodyImage = body.makeImage(), let shineImage = shine.makeImage() else { return nil }
        return GlassPicture(body: bodyImage, shine: shineImage)
    }

    // MARK: Parts

    /// Glass throws a pale shadow with a bright heart, because most of the light goes through and is focused.
    private func shadow(in context: CGContext) {
        let away = optics.lightAngle + .pi
        let drop = CGPoint(x: cos(away) * radius * 0.10, y: radius * 0.24)
        soft(radius * 0.22, opacity: optics.isDark ? 0.55 : 0.30, on: context) { layer in
            layer.addPath(outline(0.90, shift: drop))
            layer.setFillColor(optics.isDark ? Self.color(.zero) : Self.color(optics.shadow))
            layer.fillPath()
        }
        soft(radius * 0.16, opacity: min(1, (optics.isDark ? 0.34 : 0.55) * min(1.2, optics.glow)), on: context) { layer in
            layer.addPath(outline(0.42, shift: CGPoint(x: drop.x * 3.4, y: radius * 0.70)))
            layer.setFillColor(Self.color(optics.focus))
            layer.fillPath()
        }
    }

    /// Where the glass has turned over on itself. The upper leaf starts at the nick in the edge, throws a
    /// shadow on the one beneath, catches light along its lip, and melts back into the body.
    private func crease(in context: CGContext) {
        func point(_ angle: Double, _ share: Double) -> CGPoint { at(angle + form.turn, share) }
        let start = point(GlassForm.nick, 1.0), end = point(2.75, 0.62)
        let line = CGMutablePath()
        line.move(to: start)
        line.addCurve(to: end, control1: point(-0.95, 0.42), control2: point(1.75, 0.42))
        func stroke(_ color: SIMD3<Double>, _ opacity: Double, width: Double, blur: Double, shift: Double) {
            soft(blur, opacity: 1, clip: outline(), on: context) { layer in
                layer.translateBy(x: radius * 0.02 * shift, y: radius * 0.085 * shift)
                layer.addPath(line)
                layer.setLineWidth(width)
                layer.setLineCap(.round)
                layer.replacePathWithStrokedPath()
                layer.clip()
                Self.fill(layer, from: start, to: end, [
                    (0, Self.color(color, opacity)), (0.55, Self.color(color, opacity * 0.85)), (1, Self.color(color, 0))
                ])
            }
        }
        let white = SIMD3<Double>(repeating: 1)
        stroke(optics.shadow, form.fold * (optics.isDark ? 0.95 : 0.62), width: radius * 0.17, blur: radius * 0.075, shift: 1)
        stroke(optics.focus, form.fold * (optics.isDark ? 0.55 : 0.75), width: radius * 0.14, blur: radius * 0.06, shift: -1)
        stroke(white, form.fold * (optics.isDark ? 0.62 : 0.95), width: max(1.2, radius * 0.016), blur: radius * 0.006, shift: 0)
    }

    /// A hairline of light along the edge, brightest where it faces the light and where it faces away.
    private func rim(in context: CGContext) {
        let angle = optics.lightAngle, bright = optics.isDark ? 0.55 : 0.90
        let white = SIMD3<Double>(repeating: 1)
        soft(0, opacity: 1, on: context) { layer in
            layer.addPath(outline(0.996))
            layer.setLineWidth(max(1, radius * 0.008))
            layer.replacePathWithStrokedPath()
            layer.clip()
            Self.fill(layer, from: at(angle, 1), to: at(angle + .pi, 1), [
                (0, Self.color(white, bright)), (0.42, Self.color(white, bright * 0.12)),
                (0.66, Self.color(white, bright * 0.12)), (1, Self.color(white, bright * 0.8))
            ])
        }
    }

    /// The light itself, seen in the surface: a tall soft window near the edge, a much wider and fainter
    /// sheen under it, and a thin answer on the far side.
    private func reflections(in context: CGContext) {
        let angle = optics.lightAngle, white = SIMD3<Double>(repeating: 1)
        soft(radius * 0.10, opacity: optics.isDark ? 0.13 : 0.26, clip: outline(), on: context) { layer in
            layer.addPath(crescent(from: angle - 1.05, to: angle + 0.95, outer: 0.92, inner: 0.60))
            layer.setFillColor(Self.color(white))
            layer.fillPath()
        }
        soft(max(0.5, radius * 0.016), opacity: 1, on: context) { layer in
            layer.addPath(crescent(from: angle - 0.50, to: angle + 0.50, outer: 0.915, inner: 0.825))
            layer.clip()
            Self.fill(layer, from: at(angle, 0.93), to: at(angle, 0.80), [(0, Self.color(white, 0.98)), (1, Self.color(white, 0.55))])
        }
        soft(max(0.5, radius * 0.012), opacity: min(1, 0.70 * optics.glow), on: context) { layer in
            layer.addPath(crescent(from: angle + 2.55, to: angle + 3.60, outer: 0.965, inner: 0.930))
            layer.setFillColor(Self.color(white))
            layer.fillPath()
        }
    }

    // MARK: Outlines

    /// The outline drawn in towards the centre. 1 is the edge itself.
    private func outline(_ share: Double = 1, shift: CGPoint = .zero) -> CGPath {
        Self.closed(through: (0..<Self.angles).map { step in
            let point = at(Double(step) / Double(Self.angles) * 2 * .pi, share)
            return CGPoint(x: point.x + shift.x, y: point.y + shift.y)
        })
    }

    private func at(_ angle: Double, _ share: Double) -> CGPoint {
        let reach = form.reach(angle) * radius * share
        return CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach)
    }

    /// A band that follows the edge and narrows to nothing at both ends.
    private func crescent(from start: Double, to end: Double, outer: Double, inner: Double) -> CGPath {
        let steps = 18
        let middle = (outer + inner) / 2, half = (outer - inner) / 2
        func side(_ sign: Double) -> [CGPoint] {
            (0...steps).map { step in
                let t = Double(step) / Double(steps)
                // Raised to a low power, so the band is full for most of its length and rounds off at the tips.
                return at(start + (end - start) * t, middle + sign * half * pow(max(0, sin(.pi * t)), 0.45))
            }
        }
        return Self.closed(through: side(1) + side(-1).reversed().dropFirst().dropLast())
    }

    /// A smooth closed curve through every point.
    private static func closed(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard points.count > 2, let first = points.first else { return path }
        path.move(to: first)
        let count = points.count
        for index in points.indices {
            let before = points[(index + count - 1) % count], start = points[index]
            let end = points[(index + 1) % count], after = points[(index + 2) % count]
            path.addCurve(
                to: end,
                control1: CGPoint(x: start.x + (end.x - before.x) / 6, y: start.y + (end.y - before.y) / 6),
                control2: CGPoint(x: end.x - (after.x - start.x) / 6, y: end.y - (after.y - start.y) / 6)
            )
        }
        path.closeSubpath()
        return path
    }

    // MARK: Bitmaps

    private static let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    private static func color(_ rgb: SIMD3<Double>, _ opacity: Double = 1) -> CGColor {
        CGColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: min(1, max(0, opacity)))
    }

    private static func fill(_ context: CGContext, from start: CGPoint, to end: CGPoint, _ stops: [(CGFloat, CGColor)]) {
        guard let gradient = CGGradient(colorsSpace: space, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0)) else { return }
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private func bitmap(_ side: Int? = nil) -> CGContext? {
        let side = side ?? self.side
        return CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: Self.space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    /// Draws out of focus. Whatever is well blurred has no detail left to lose, so it's drawn small, blurred
    /// small and enlarged, which takes a fraction of the time.
    private func soft(_ blur: Double, opacity: Double, clip: CGPath? = nil, on context: CGContext, draw: (CGContext) -> Void) {
        let scale = min(1, 3.5 / max(blur, 0.001))
        let small = max(8, Int((Double(side) * scale).rounded(.up)))
        guard let layer = bitmap(small) else { return }
        let exact = Double(small) / Double(side)
        // Everything here is worked out with y running down, as on screen. Core Graphics has it running up.
        layer.translateBy(x: 0, y: CGFloat(small))
        layer.scaleBy(x: exact, y: -exact)
        layer.saveGState()
        draw(layer)
        layer.restoreGState()
        Self.blur(layer, sigma: blur * exact)
        guard let image = layer.makeImage() else { return }
        let whole = CGRect(x: 0, y: 0, width: side, height: side)
        context.saveGState()
        if let clip {
            context.translateBy(x: 0, y: whole.height)
            context.scaleBy(x: 1, y: -1)
            context.addPath(clip)
            context.clip()
            context.scaleBy(x: 1, y: -1)
            context.translateBy(x: 0, y: -whole.height)
        }
        context.setAlpha(opacity)
        context.interpolationQuality = .high
        context.draw(image, in: whole)
        context.restoreGState()
    }

    /// Three box blurs in a row are as good as a Gaussian to the eye.
    private static func blur(_ context: CGContext, sigma: Double) {
        guard sigma > 0.2, let data = context.data else { return }
        let width = max(3, Int((4 * sigma * sigma + 1).squareRoot().rounded()) | 1)
        let bytes = context.bytesPerRow * context.height
        let scratch = UnsafeMutableRawPointer.allocate(byteCount: bytes, alignment: 64)
        defer { scratch.deallocate() }
        let height = vImagePixelCount(context.height), across = vImagePixelCount(context.width)
        var here = vImage_Buffer(data: data, height: height, width: across, rowBytes: context.bytesPerRow)
        var there = vImage_Buffer(data: scratch, height: height, width: across, rowBytes: context.bytesPerRow)
        var clear: [UInt8] = [0, 0, 0, 0]
        for _ in 0..<3 {
            vImageBoxConvolve_ARGB8888(&here, &there, nil, 0, 0, UInt32(width), UInt32(width), &clear, vImage_Flags(kvImageBackgroundColorFill))
            swap(&here, &there)
        }
        // An odd number of passes leaves the result in the scratch buffer.
        memcpy(data, scratch, bytes)
    }
}
