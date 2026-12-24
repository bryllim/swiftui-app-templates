import SwiftUI

/// Reads the `d` attribute of an SVG `<path>`, so any 24-unit icon can be pasted in as a string.
///
/// Supports every command (M L H V C S Q T A Z, absolute and relative). Malformed data stops the
/// parse and returns what was understood so far, the same as browsers do.
enum SVGPath {
    static func parse(_ data: String) -> Path {
        var reader = Reader(data)
        var pen = Pen()
        while let command = reader.command() {
            repeat {
                guard pen.run(command, &reader) else { return pen.path }
            } while reader.hasNumber && command.lowercased() != "z"
        }
        return pen.path
    }

    // MARK: Tokens

    private struct Reader {
        private let characters: [Character]
        private var position = 0

        init(_ data: String) { characters = Array(data) }

        private mutating func skipSeparators() {
            while position < characters.count, characters[position].isWhitespace || characters[position] == "," { position += 1 }
        }

        mutating func command() -> Character? {
            skipSeparators()
            guard position < characters.count, characters[position].isLetter else { return nil }
            defer { position += 1 }
            return characters[position]
        }

        var hasNumber: Bool {
            mutating get {
                skipSeparators()
                guard position < characters.count else { return false }
                return characters[position].isNumber || "+-.".contains(characters[position])
            }
        }

        /// Handles run-together forms such as `1.5.5-2`, which mean 1.5, 0.5 and -2.
        mutating func number() -> Double? {
            skipSeparators()
            var text = ""
            var seenPoint = false
            while position < characters.count {
                let character = characters[position]
                if character.isNumber {
                    text.append(character)
                } else if "+-".contains(character), text.isEmpty || text.last == "e" {
                    text.append(character)
                } else if character == ".", !seenPoint {
                    seenPoint = true
                    text.append(character)
                } else if character == "e" || character == "E", !text.isEmpty {
                    seenPoint = true
                    text.append("e")
                } else {
                    break
                }
                position += 1
            }
            return Double(text)
        }

        /// Arc flags are single digits and may touch what follows: `a1 1 0 0110 5`.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard position < characters.count, "01".contains(characters[position]) else { return nil }
            defer { position += 1 }
            return characters[position] == "1"
        }

        mutating func numbers(_ count: Int) -> [Double]? {
            var values: [Double] = []
            for _ in 0..<count {
                guard let value = number() else { return nil }
                values.append(value)
            }
            return values
        }
    }

    // MARK: Drawing

    private struct Pen {
        var path = Path()
        private var here = CGPoint.zero
        private var start = CGPoint.zero
        /// Mirror points for the smooth curve commands, valid only straight after a matching curve.
        private var cubicControl: CGPoint?
        private var quadControl: CGPoint?

        mutating func run(_ command: Character, _ reader: inout Reader) -> Bool {
            let origin = command.isLowercase ? here : .zero
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: origin.x + x, y: origin.y + y) }
            var nextCubic: CGPoint?
            var nextQuad: CGPoint?

            switch command.lowercased() {
            case "m":
                guard let v = reader.numbers(2) else { return false }
                here = point(v[0], v[1])
                start = here
                path.move(to: here)
                // Further pairs after a move are lines.
                while reader.hasNumber {
                    guard let more = reader.numbers(2) else { return false }
                    let base = command.isLowercase ? here : .zero
                    line(to: CGPoint(x: base.x + more[0], y: base.y + more[1]))
                }
            case "l":
                guard let v = reader.numbers(2) else { return false }
                line(to: point(v[0], v[1]))
            case "h":
                guard let x = reader.number() else { return false }
                line(to: CGPoint(x: origin.x + x, y: here.y))
            case "v":
                guard let y = reader.number() else { return false }
                line(to: CGPoint(x: here.x, y: origin.y + y))
            case "c", "s":
                let smooth = command.lowercased() == "s"
                guard let v = reader.numbers(smooth ? 4 : 6) else { return false }
                let first = smooth ? mirror(cubicControl) : point(v[0], v[1])
                let rest = smooth ? v[...] : v[2...]
                let second = point(rest[rest.startIndex], rest[rest.startIndex + 1])
                here = point(rest[rest.startIndex + 2], rest[rest.startIndex + 3])
                path.addCurve(to: here, control1: first, control2: second)
                nextCubic = second
            case "q", "t":
                let smooth = command.lowercased() == "t"
                guard let v = reader.numbers(smooth ? 2 : 4) else { return false }
                let control = smooth ? mirror(quadControl) : point(v[0], v[1])
                here = smooth ? point(v[0], v[1]) : point(v[2], v[3])
                path.addQuadCurve(to: here, control: control)
                nextQuad = control
            case "a":
                guard let r = reader.numbers(3), let large = reader.flag(), let sweep = reader.flag(),
                      let v = reader.numbers(2) else { return false }
                arc(to: point(v[0], v[1]), rx: abs(r[0]), ry: abs(r[1]), rotation: r[2] * .pi / 180, large: large, sweep: sweep)
            case "z":
                path.closeSubpath()
                here = start
            default:
                return false
            }
            cubicControl = nextCubic
            quadControl = nextQuad
            return true
        }

        private mutating func line(to point: CGPoint) {
            here = point
            path.addLine(to: point)
        }

        private func mirror(_ control: CGPoint?) -> CGPoint {
            guard let control else { return here }
            return CGPoint(x: 2 * here.x - control.x, y: 2 * here.y - control.y)
        }

        /// Endpoint to centre conversion from the SVG specification (appendix F.6), then one cubic per
        /// quarter turn.
        private mutating func arc(to end: CGPoint, rx: Double, ry: Double, rotation: Double, large: Bool, sweep: Bool) {
            guard rx > 0, ry > 0, end != here else {
                line(to: end)
                return
            }
            let cosine = cos(rotation), sine = sin(rotation)
            let dx = (here.x - end.x) / 2, dy = (here.y - end.y) / 2
            let x1 = cosine * dx + sine * dy, y1 = -sine * dx + cosine * dy
            let stretch = max(1, (x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)).squareRoot())
            let rx = rx * stretch, ry = ry * stretch
            let under = rx * rx * y1 * y1 + ry * ry * x1 * x1
            let factor = (max(0, (rx * rx * ry * ry - under) / under)).squareRoot() * (large == sweep ? -1 : 1)
            let cx1 = factor * rx * y1 / ry, cy1 = -factor * ry * x1 / rx
            let centre = CGPoint(
                x: cosine * cx1 - sine * cy1 + (here.x + end.x) / 2,
                y: sine * cx1 + cosine * cy1 + (here.y + end.y) / 2
            )
            let from = atan2((y1 - cy1) / ry, (x1 - cx1) / rx)
            var turn = atan2((-y1 - cy1) / ry, (-x1 - cx1) / rx) - from
            if sweep, turn < 0 { turn += 2 * .pi }
            if !sweep, turn > 0 { turn -= 2 * .pi }

            let place = CGAffineTransform(translationX: centre.x, y: centre.y).rotated(by: rotation).scaledBy(x: rx, y: ry)
            let pieces = max(1, Int((abs(turn) / (.pi / 2)).rounded(.up)))
            let step = turn / Double(pieces)
            let handle = 4 / 3 * tan(step / 4)
            for piece in 0..<pieces {
                let a = from + Double(piece) * step, b = a + step
                path.addCurve(
                    to: CGPoint(x: cos(b), y: sin(b)).applying(place),
                    control1: CGPoint(x: cos(a) - handle * sin(a), y: sin(a) + handle * cos(a)).applying(place),
                    control2: CGPoint(x: cos(b) + handle * sin(b), y: sin(b) - handle * cos(b)).applying(place)
                )
            }
            here = end
        }
    }
}
