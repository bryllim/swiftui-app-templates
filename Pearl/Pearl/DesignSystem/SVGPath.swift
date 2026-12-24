import SwiftUI

/// Reads the `d` attribute of an SVG path, so icons can be pasted straight from a drawing tool.
/// Handles every path command, absolute and relative.
struct SVGPath {
    private var numbers: Scanner
    private var path = Path()
    private var current = CGPoint.zero
    private var start = CGPoint.zero
    /// The last curve's control point, which smooth commands reflect.
    private var lastCubic: CGPoint?
    private var lastQuad: CGPoint?

    /// Returns nil when the data is malformed.
    static func parse(_ data: String) -> Path? {
        var parser = SVGPath(numbers: Scanner(data))
        return parser.run() ? parser.path : nil
    }

    private init(numbers: Scanner) { self.numbers = numbers }

    private mutating func run() -> Bool {
        guard var command = numbers.command(), command == "M" || command == "m" else { return false }
        while true {
            guard draw(command) else { return false }
            if let next = numbers.command() {
                command = next
            } else if numbers.isAtEnd {
                return true
            } else if command.lowercased() == "z" {
                return false
            } else if command == "M" {
                // Extra pairs after a move are lines, by the SVG specification.
                command = "L"
            } else if command == "m" {
                command = "l"
            }
        }
    }

    private mutating func draw(_ command: Character) -> Bool {
        let relative = command.isLowercase
        var cubic: CGPoint?
        var quad: CGPoint?
        switch command.uppercased() {
        case "M":
            guard let end = point(relative) else { return false }
            path.move(to: end)
            (current, start) = (end, end)
        case "L":
            guard let end = point(relative) else { return false }
            line(to: end)
        case "H":
            guard let x = numbers.number() else { return false }
            line(to: CGPoint(x: relative ? current.x + x : x, y: current.y))
        case "V":
            guard let y = numbers.number() else { return false }
            line(to: CGPoint(x: current.x, y: relative ? current.y + y : y))
        case "C":
            guard let c1 = point(relative), let c2 = point(relative), let end = point(relative) else { return false }
            path.addCurve(to: end, control1: c1, control2: c2)
            (current, cubic) = (end, c2)
        case "S":
            guard let c2 = point(relative), let end = point(relative) else { return false }
            path.addCurve(to: end, control1: reflected(lastCubic), control2: c2)
            (current, cubic) = (end, c2)
        case "Q":
            guard let control = point(relative), let end = point(relative) else { return false }
            path.addQuadCurve(to: end, control: control)
            (current, quad) = (end, control)
        case "T":
            guard let end = point(relative) else { return false }
            let control = reflected(lastQuad)
            path.addQuadCurve(to: end, control: control)
            (current, quad) = (end, control)
        case "A":
            guard let rx = numbers.number(), let ry = numbers.number(), let tilt = numbers.number(),
                  let large = numbers.flag(), let sweep = numbers.flag(), let end = point(relative)
            else { return false }
            arc(to: end, radii: CGSize(width: abs(rx), height: abs(ry)), tilt: tilt * .pi / 180, large: large, sweep: sweep)
        case "Z":
            path.closeSubpath()
            current = start
        default:
            return false
        }
        (lastCubic, lastQuad) = (cubic, quad)
        return true
    }

    private mutating func point(_ relative: Bool) -> CGPoint? {
        guard let x = numbers.number(), let y = numbers.number() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }

    private mutating func line(to end: CGPoint) {
        path.addLine(to: end)
        current = end
    }

    private func reflected(_ control: CGPoint?) -> CGPoint {
        guard let control else { return current }
        return CGPoint(x: 2 * current.x - control.x, y: 2 * current.y - control.y)
    }

    /// Endpoint-to-centre conversion from the SVG specification, appendix B.2.4,
    /// then one cubic per quarter turn.
    private mutating func arc(to end: CGPoint, radii: CGSize, tilt: CGFloat, large: Bool, sweep: Bool) {
        let from = current
        defer { current = end }
        guard radii.width > 0, radii.height > 0, from != end else { return path.addLine(to: end) }
        let half = CGPoint(x: (from.x - end.x) / 2, y: (from.y - end.y) / 2)
        let x = cos(tilt) * half.x + sin(tilt) * half.y
        let y = -sin(tilt) * half.x + cos(tilt) * half.y
        var (rx, ry) = (radii.width, radii.height)
        // Radii too small to span the gap grow until they just do.
        let stretch = (x * x) / (rx * rx) + (y * y) / (ry * ry)
        if stretch > 1 {
            rx *= stretch.squareRoot()
            ry *= stretch.squareRoot()
        }
        let top = rx * rx * ry * ry - rx * rx * y * y - ry * ry * x * x
        let factor = (max(top, 0) / (rx * rx * y * y + ry * ry * x * x)).squareRoot() * (large == sweep ? -1 : 1)
        let (cx, cy) = (factor * rx * y / ry, -factor * ry * x / rx)

        let first = atan2((y - cy) / ry, (x - cx) / rx)
        var turn = atan2((-y - cy) / ry, (-x - cx) / rx) - first
        if sweep, turn < 0 { turn += 2 * .pi }
        if !sweep, turn > 0 { turn -= 2 * .pi }

        let toPage = CGAffineTransform(
            translationX: cos(tilt) * cx - sin(tilt) * cy + (from.x + end.x) / 2,
            y: sin(tilt) * cx + cos(tilt) * cy + (from.y + end.y) / 2
        ).rotated(by: tilt).scaledBy(x: rx, y: ry)

        let pieces = max(Int((abs(turn) / (.pi / 2)).rounded(.up)), 1)
        let step = turn / CGFloat(pieces)
        let handle = 4 / 3 * tan(step / 4)
        for index in 0..<pieces {
            let a = first + CGFloat(index) * step
            let b = a + step
            path.addCurve(
                to: CGPoint(x: cos(b), y: sin(b)).applying(toPage),
                control1: CGPoint(x: cos(a) - handle * sin(a), y: sin(a) + handle * cos(a)).applying(toPage),
                control2: CGPoint(x: cos(b) + handle * sin(b), y: sin(b) - handle * cos(b)).applying(toPage)
            )
        }
    }
}

extension SVGPath {
    /// Walks the text one token at a time. Numbers may run together, as in "1.5.5-2".
    private struct Scanner {
        private let characters: [Character]
        private var index = 0

        init(_ text: String) { characters = Array(text) }

        var isAtEnd: Bool { mutatingCopy { $0.skipSeparators(); return $0.index >= $0.characters.count } }

        mutating func command() -> Character? {
            skipSeparators()
            guard index < characters.count, characters[index].isLetter, characters[index] != "e" else { return nil }
            defer { index += 1 }
            return characters[index]
        }

        mutating func number() -> CGFloat? {
            skipSeparators()
            let begin = index
            var seenPoint = false
            var seenExponent = false
            while index < characters.count {
                let character = characters[index]
                let follows = index == begin || characters[index - 1] == "e" || characters[index - 1] == "E"
                if character.isASCII, character.isNumber {
                } else if character == ".", !seenPoint, !seenExponent {
                    seenPoint = true
                } else if character == "-" || character == "+", follows {
                } else if character == "e" || character == "E", index > begin, !seenExponent {
                    seenExponent = true
                } else {
                    break
                }
                index += 1
            }
            return Double(String(characters[begin..<index])).map { CGFloat($0) }
        }

        /// Arc flags are a single 0 or 1 and need no separator after them.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < characters.count, characters[index] == "0" || characters[index] == "1" else { return nil }
            defer { index += 1 }
            return characters[index] == "1"
        }

        private mutating func skipSeparators() {
            while index < characters.count, characters[index].isWhitespace || characters[index] == "," { index += 1 }
        }

        private func mutatingCopy<Result>(_ body: (inout Scanner) -> Result) -> Result {
            var copy = self
            return body(&copy)
        }
    }
}
