import CoreGraphics
import CoreText
import Foundation

/// What is printed on one side's label.
struct LabelContent: Sendable, Hashable {
    var design: LabelDesign
    var title: String
    var artist: String
    var side: Side
    /// Colours the ink, or the whole paper.
    var colour: Colourway.Tint
}

/// Prints labels. Everything on one is drawn from a rule: no pictures are stored.
enum LabelArt {
    private typealias RGB = (Double, Double, Double)

    /// `diameter` is in pixels. Small labels leave out the words, which could not be read anyway.
    static func image(_ content: LabelContent, diameter: Int) -> CGImage? {
        guard diameter > 4, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: diameter, height: diameter, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let radius = Double(diameter) / 2
        // From here on the label is a circle of radius 1 with y running down.
        context.translateBy(x: radius, y: radius)
        context.scaleBy(x: radius, y: -radius)
        let (paper, ink) = colours(content)
        context.addEllipse(in: circle(1 - 0.6 / radius))
        context.clip()
        fill(context, paper)
        context.fill(CGRect(x: -1, y: -1, width: 2, height: 2))
        let isDetailed = diameter > 90
        draw(content.design.motif, in: context, ink: ink, seed: UInt64(abs(content.title.unicodeScalars.reduce(7) { $0 &* 31 &+ Int($1.value) })))
        if isDetailed { words(content, in: context, ink: ink, paper: paper) }
        press(context, isDetailed: isDetailed)
        // The spindle hole.
        context.setBlendMode(.clear)
        context.fillEllipse(in: circle(0.072))
        return context.makeImage()
    }

    /// The label's ink and paper, chosen so that the words are always easy to read.
    private static func colours(_ content: LabelContent) -> (paper: RGB, ink: RGB) {
        let deep = deepened(content.colour)
        return switch content.design.paper {
        case .white: ((0.925, 0.928, 0.925), deep)
        case .charcoal: ((0.135, 0.138, 0.145), (0.90, 0.905, 0.91))
        case .deep: (deep, (0.95, 0.94, 0.935))
        }
    }

    /// The record's colour, dark enough to print with.
    private static func deepened(_ tint: Colourway.Tint) -> RGB {
        func encode(_ x: Double) -> Double { pow(max(x, 0), 1 / 2.2) }
        let share = min(0.045 / max(tint.brightness, 0.001), 1)
        return (encode(tint.red * share), encode(tint.green * share), encode(tint.blue * share))
    }

    private static func circle(_ radius: Double) -> CGRect { CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2) }
    private static func fill(_ context: CGContext, _ c: RGB, _ alpha: Double = 1) { context.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: alpha) }
    private static func stroke(_ context: CGContext, _ c: RGB, _ alpha: Double = 1) { context.setStrokeColor(red: c.0, green: c.1, blue: c.2, alpha: alpha) }

    // MARK: Words

    private static func words(_ content: LabelContent, in context: CGContext, ink: RGB, paper: RGB) {
        line(content.title, size: 0.235, weight: 460, width: 75, at: CGPoint(x: 0, y: 0.415), fitting: 1.50, in: context, ink: ink)
        line(content.artist, size: 0.105, weight: 460, width: 90, at: CGPoint(x: 0, y: 0.575), fitting: 1.30, in: context, ink: ink)
        line(content.side.rawValue, size: 0.20, weight: 480, width: 75, at: CGPoint(x: -0.70, y: 0.07), fitting: 0.4, in: context, ink: ink)
        line("33⅓", size: 0.115, weight: 460, width: 80, at: CGPoint(x: 0.70, y: 0.04), fitting: 0.4, in: context, ink: ink)
        line("Lacquer", size: 0.075, weight: 500, width: 100, at: CGPoint(x: 0, y: 0.80), fitting: 0.8, in: context, ink: ink)
    }

    private static func line(_ text: String, size: Double, weight: Double, width: Double, at point: CGPoint, fitting: Double, in context: CGContext, ink: RGB) {
        // Set at a hundred times the size, because Core Text rounds small sizes.
        let font = Typeface.ctFont(size: size * 100, weight: weight, width: width)
        let colour = CGColor(srgbRed: ink.0, green: ink.1, blue: ink.2, alpha: 1)
        let words = CFAttributedStringCreate(nil, text as CFString, [kCTFontAttributeName: font, kCTForegroundColorAttributeName: colour] as CFDictionary)
        guard let words else { return }
        let line = CTLineCreateWithAttributedString(words), measured = CTLineGetTypographicBounds(line, nil, nil, nil) / 100
        let scale = min(fitting / max(measured, 0.001), 1) / 100
        context.saveGState()
        context.translateBy(x: point.x - measured * scale * 50, y: point.y)
        context.scaleBy(x: scale, y: -scale)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    // MARK: Paper

    /// The ring the press leaves in the paper, the shade where it dips, and the light across it.
    private static func press(_ context: CGContext, isDetailed: Bool) {
        guard isDetailed else { return }
        for (radius, alpha) in [(0.300, 0.16), (0.307, -0.22), (0.965, 0.10)] {
            context.setStrokeColor(gray: alpha > 0 ? 0 : 1, alpha: abs(alpha))
            context.setLineWidth(0.007)
            context.strokeEllipse(in: circle(radius))
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let shade = CGGradient(colorSpace: space, colorComponents: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.13], locations: [0, 0.80, 1], count: 3) else { return }
        context.drawRadialGradient(shade, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
    }

    // MARK: Motifs

    private static func draw(_ motif: LabelDesign.Motif, in context: CGContext, ink: RGB, seed: UInt64) {
        var random = Xorshift(seed: seed | 1)
        context.saveGState()
        // The picture has the top of the label. The words have the rest.
        context.clip(to: CGRect(x: -1, y: -1, width: 2, height: 0.88))
        stroke(context, ink)
        fill(context, ink)
        switch motif {
        case .tide:
            for row in 0..<9 {
                let y = -0.86 + Double(row) * 0.088, swell = 0.012 + Double(row) * 0.0042
                context.setLineWidth(0.006 + Double(row) * 0.0045)
                trace(context, from: -1, to: 1) { x in y + sin(x * 7.5 + Double(row) * 0.9) * swell + sin(x * 3.1 - Double(row) * 0.6) * swell }
            }
        case .embers:
            for _ in 0..<150 {
                let x = random.next() * 2 - 1, lift = pow(random.next(), 1.9), size = 0.004 + (1 - lift) * 0.016 * random.next()
                fill(context, ink, 0.35 + (1 - lift) * 0.65)
                context.fillEllipse(in: CGRect(x: x * (0.35 + lift * 0.6) - size, y: -0.20 - lift * 0.76 - size, width: size * 2, height: size * 2))
            }
        case .sun:
            for row in 0..<8 {
                let y = -0.22 - Double(row) * 0.078, half = max(0.52 * 0.52 - pow(y + 0.24, 2), 0).squareRoot()
                context.fill(CGRect(x: -half, y: y - 0.056 + Double(row) * 0.004, width: half * 2, height: 0.056 - Double(row) * 0.0055))
            }
        case .furrows:
            context.setLineWidth(0.010)
            for step in -14...14 {
                let far = Double(step) * 0.030, near = Double(step) * 0.17
                context.move(to: CGPoint(x: far + 0.10, y: -0.66))
                context.addCurve(to: CGPoint(x: near, y: -0.12), control1: CGPoint(x: far * 1.3 + 0.08, y: -0.50), control2: CGPoint(x: near * 0.8, y: -0.34))
            }
            context.strokePath()
            context.fill(CGRect(x: -1, y: -0.668, width: 2, height: 0.008))
        case .wake:
            for step in 0..<9 {
                let spread = 0.05 + Double(step) * 0.115
                context.setLineWidth(0.012 - Double(step) * 0.0009)
                context.move(to: CGPoint(x: -spread, y: -0.12))
                context.addQuadCurve(to: CGPoint(x: 0, y: -0.86), control: CGPoint(x: -spread * 0.34, y: -0.50))
                context.addQuadCurve(to: CGPoint(x: spread, y: -0.12), control: CGPoint(x: spread * 0.34, y: -0.50))
            }
            context.strokePath()
        case .frost:
            context.setLineWidth(0.007)
            for arm in 0..<24 {
                let angle = Double(arm) / 24 * 2 * .pi, reach = arm % 4 == 0 ? 0.36 : arm % 2 == 0 ? 0.25 : 0.15
                context.move(to: CGPoint(x: cos(angle) * 0.05, y: -0.52 + sin(angle) * 0.05))
                context.addLine(to: CGPoint(x: cos(angle) * reach, y: -0.52 + sin(angle) * reach))
            }
            context.strokePath()
        case .halves:
            context.fill(CGRect(x: -1, y: -1, width: 1, height: 0.88))
            context.setLineWidth(0.006)
            for step in 1..<12 {
                let x = pow(Double(step) / 11, 1.6)
                context.move(to: CGPoint(x: x, y: -1))
                context.addLine(to: CGPoint(x: x, y: -0.12))
            }
            context.strokePath()
        case .isobars:
            context.setLineWidth(0.0075)
            for ring in 1..<15 {
                let size = Double(ring) * 0.082
                context.move(to: bent(size, 0))
                for step in 1...120 { context.addLine(to: bent(size, Double(step) / 120 * 2 * .pi)) }
            }
            context.strokePath()
        case .cues:
            // Strips of tape laid end to end, cut to different lengths.
            for row in 0..<6 {
                var x = -1 + random.next() * 0.25
                while x < 1 {
                    let length = 0.10 + random.next() * 0.55
                    fill(context, ink, random.next() < 0.55 ? 1 : 0.32)
                    context.fill(CGRect(x: x, y: -0.86 + Double(row) * 0.118, width: length, height: 0.058))
                    x += length + 0.045
                }
            }
        }
        context.restoreGState()
    }

    private static func bent(_ size: Double, _ angle: Double) -> CGPoint {
        let wander = 1 + 0.16 * sin(angle * 2 + size * 3) + 0.09 * sin(angle * 3 - size * 5)
        return CGPoint(x: -0.18 + cos(angle) * size * wander * 1.25, y: -0.58 + sin(angle) * size * wander * 0.8)
    }

    private static func trace(_ context: CGContext, from: Double, to: Double, _ height: (Double) -> Double) {
        context.move(to: CGPoint(x: from, y: height(from)))
        for step in 1...80 {
            let x = from + (to - from) * Double(step) / 80
            context.addLine(to: CGPoint(x: x, y: height(x)))
        }
        context.strokePath()
    }
}
