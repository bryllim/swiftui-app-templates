import SwiftUI

/// Turns SVG path data (the `d` attribute) into a `Path`. Paste a path from any 24 x 24 icon and it will draw.
/// Supports every command, absolute and relative, with implicit repeats. Unknown input ends the path early
/// instead of failing.
struct SVGPath {
    private var scanner: Scanner
    private var path = Path()
    private var current = CGPoint.zero
    private var subpathStart = CGPoint.zero
    /// Reflected control points for S and T.
    private var lastCubic: CGPoint?
    private var lastQuad: CGPoint?

    static func path(from data: String) -> Path {
        var parser = SVGPath(data)
        return parser.parse()
    }

    private init(_ data: String) {
        scanner = Scanner(string: data)
        scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n\t")
    }

    private static let commands = CharacterSet(charactersIn: "MmLlHhVvCcSsQqTtAaZz")

    private mutating func parse() -> Path {
        while let letters = scanner.scanCharacters(from: Self.commands) {
            // "ZM" arrives as one run; only the last letter can be followed by numbers.
            for letter in letters.dropLast() { _ = run(letter, repeating: false) }
            guard let command = letters.last else { break }
            var next = command
            var isFirst = true
            while run(next, repeating: !isFirst) {
                isFirst = false
                if command == "Z" || command == "z" { break }
                // Extra pairs after a moveto are linetos.
                if command == "M" { next = "L" } else if command == "m" { next = "l" }
            }
        }
        return path
    }

    private mutating func number() -> CGFloat? { scanner.scanDouble().map { CGFloat($0) } }

    /// Arc flags may be written with no separator, as in "0 01.5".
    private mutating func flag() -> Bool? {
        scanner.scanCharacter().flatMap { $0 == "1" ? true : $0 == "0" ? false : nil }
    }

    private mutating func point(relative: Bool) -> CGPoint? {
        guard let x = number(), let y = number() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }

    /// Runs one command. False when its numbers have run out.
    private mutating func run(_ command: Character, repeating: Bool) -> Bool {
        let relative = command.isLowercase
        var cubic: CGPoint?, quad: CGPoint?
        switch command.lowercased() {
        case "m":
            guard let to = point(relative: relative) else { return false }
            path.move(to: to)
            (current, subpathStart) = (to, to)
        case "l":
            guard let to = point(relative: relative) else { return false }
            line(to: to)
        case "h":
            guard let x = number() else { return false }
            line(to: CGPoint(x: relative ? current.x + x : x, y: current.y))
        case "v":
            guard let y = number() else { return false }
            line(to: CGPoint(x: current.x, y: relative ? current.y + y : y))
        case "c":
            guard let c1 = point(relative: relative), let c2 = point(relative: relative),
                  let to = point(relative: relative) else { return false }
            path.addCurve(to: to, control1: c1, control2: c2)
            (current, cubic) = (to, c2)
        case "s":
            guard let c2 = point(relative: relative), let to = point(relative: relative) else { return false }
            path.addCurve(to: to, control1: reflect(lastCubic), control2: c2)
            (current, cubic) = (to, c2)
        case "q":
            guard let c = point(relative: relative), let to = point(relative: relative) else { return false }
            path.addQuadCurve(to: to, control: c)
            (current, quad) = (to, c)
        case "t":
            guard let to = point(relative: relative) else { return false }
            let c = reflect(lastQuad)
            path.addQuadCurve(to: to, control: c)
            (current, quad) = (to, c)
        case "a":
            guard let rx = number(), let ry = number(), let turn = number(), let large = flag(), let sweep = flag(),
                  let to = point(relative: relative) else { return false }
            arc(to: to, radii: CGSize(width: abs(rx), height: abs(ry)), turn: turn * .pi / 180, large: large, sweep: sweep)
            current = to
        case "z" where !repeating:
            path.closeSubpath()
            current = subpathStart
        default:
            return false
        }
        (lastCubic, lastQuad) = (cubic, quad)
        return true
    }

    private mutating func line(to point: CGPoint) {
        path.addLine(to: point)
        current = point
    }

    private func reflect(_ control: CGPoint?) -> CGPoint {
        control.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
    }

    /// Endpoint to centre conversion, from the SVG specification (appendix B.2.4).
    private mutating func arc(to end: CGPoint, radii: CGSize, turn: CGFloat, large: Bool, sweep: Bool) {
        guard radii.width > 0, radii.height > 0, end != current else { return line(to: end) }
        let dx = (current.x - end.x) / 2, dy = (current.y - end.y) / 2
        let x1 = cos(turn) * dx + sin(turn) * dy, y1 = -sin(turn) * dx + cos(turn) * dy
        let overshoot = max(1, sqrt(x1 * x1 / (radii.width * radii.width) + y1 * y1 / (radii.height * radii.height)))
        let rx = radii.width * overshoot, ry = radii.height * overshoot
        let top = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let bottom = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let factor = (large == sweep ? -1 : 1) * sqrt(max(0, top / bottom))
        let cx = factor * rx * y1 / ry, cy = -factor * ry * x1 / rx
        let start = atan2((y1 - cy) / ry, (x1 - cx) / rx)
        var sweepAngle = atan2((-y1 - cy) / ry, (-x1 - cx) / rx) - start
        if sweep, sweepAngle < 0 { sweepAngle += 2 * .pi }
        if !sweep, sweepAngle > 0 { sweepAngle -= 2 * .pi }
        // Scaling a unit circle keeps this correct for ellipses at any rotation.
        let place = CGAffineTransform(
            translationX: cos(turn) * cx - sin(turn) * cy + (current.x + end.x) / 2,
            y: sin(turn) * cx + cos(turn) * cy + (current.y + end.y) / 2
        ).rotated(by: turn).scaledBy(x: rx, y: ry)
        path.addRelativeArc(center: .zero, radius: 1, startAngle: .radians(start), delta: .radians(sweepAngle), transform: place)
    }
}
