import SwiftUI

/// Turns SVG path data (the `d` attribute) into a SwiftUI `Path`.
/// Covers every command in SVG 1.1: M L H V C S Q T A Z, absolute and relative.
enum SVGPath {
    static func parse(_ data: String) -> Path {
        var reader = Reader(data)
        var path = Path()
        var current = CGPoint.zero, start = CGPoint.zero
        /// The previous curve's second control point, for the smooth commands.
        var control: CGPoint?
        var command: Character = "M"

        while reader.skipSeparators() {
            if let next = reader.command() {
                command = next
            } else if command == "M" {
                command = "L"       // Extra pairs after a move are lines.
            } else if command == "m" {
                command = "l"
            }
            let relative = command.isLowercase
            func offset(_ x: Double, _ y: Double) -> CGPoint {
                relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
            }
            func point() -> CGPoint? {
                guard let x = reader.number(), let y = reader.number() else { return nil }
                return offset(x, y)
            }
            func mirrored() -> CGPoint {
                control.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
            }

            switch Character(command.uppercased()) {
            case "M":
                guard let to = point() else { return path }
                path.move(to: to)
                (current, start, control) = (to, to, nil)
            case "L":
                guard let to = point() else { return path }
                path.addLine(to: to)
                (current, control) = (to, nil)
            case "H":
                guard let x = reader.number() else { return path }
                current.x = relative ? current.x + x : x
                path.addLine(to: current)
                control = nil
            case "V":
                guard let y = reader.number() else { return path }
                current.y = relative ? current.y + y : y
                path.addLine(to: current)
                control = nil
            case "C":
                guard let a = point(), let b = point(), let to = point() else { return path }
                path.addCurve(to: to, control1: a, control2: b)
                (current, control) = (to, b)
            case "S":
                let a = mirrored()
                guard let b = point(), let to = point() else { return path }
                path.addCurve(to: to, control1: a, control2: b)
                (current, control) = (to, b)
            case "Q":
                guard let a = point(), let to = point() else { return path }
                path.addQuadCurve(to: to, control: a)
                (current, control) = (to, a)
            case "T":
                let a = mirrored()
                guard let to = point() else { return path }
                path.addQuadCurve(to: to, control: a)
                (current, control) = (to, a)
            case "A":
                guard let rx = reader.number(), let ry = reader.number(), let turn = reader.number(),
                      let large = reader.flag(), let sweep = reader.flag(), let to = point() else { return path }
                path.addSVGArc(from: current, to: to, rx: rx, ry: ry, rotation: turn * .pi / 180, large: large, sweep: sweep)
                (current, control) = (to, nil)
            case "Z":
                path.closeSubpath()
                (current, control) = (start, nil)
            default:
                return path
            }
        }
        return path
    }

    private struct Reader {
        private let text: [Character]
        private var index = 0

        init(_ string: String) { text = Array(string) }

        /// False at the end of the data.
        mutating func skipSeparators() -> Bool {
            while index < text.count, text[index] == "," || text[index].isWhitespace { index += 1 }
            return index < text.count
        }

        mutating func command() -> Character? {
            guard index < text.count, "MmLlHhVvCcSsQqTtAaZz".contains(text[index]) else { return nil }
            defer { index += 1 }
            return text[index]
        }

        /// Arc flags are single digits and may be packed together, as in "a4 4 0 01-3 2".
        mutating func flag() -> Bool? {
            guard skipSeparators(), text[index] == "0" || text[index] == "1" else { return nil }
            defer { index += 1 }
            return text[index] == "1"
        }

        mutating func number() -> Double? {
            guard skipSeparators() else { return nil }
            let begin = index
            var seenDot = false, seenDigit = false
            while index < text.count {
                let c = text[index]
                if c == "-" || c == "+" {
                    if index != begin, text[index - 1] != "e", text[index - 1] != "E" { break }
                } else if c == "." {
                    if seenDot { break }
                    seenDot = true
                } else if c == "e" || c == "E" {
                    if !seenDigit { break }
                    seenDot = true
                } else if c.isNumber {
                    seenDigit = true
                } else {
                    break
                }
                index += 1
            }
            guard let value = Double(String(text[begin..<index])) else {
                index = begin
                return nil
            }
            return value
        }
    }
}

private extension Path {
    /// Endpoint to centre conversion, following the SVG specification's appendix F.6.
    mutating func addSVGArc(from a: CGPoint, to b: CGPoint, rx: Double, ry: Double, rotation: Double, large: Bool, sweep: Bool) {
        var (rx, ry) = (abs(rx), abs(ry))
        guard rx > 0, ry > 0, a != b else {
            addLine(to: b)
            return
        }
        let (c, s) = (cos(rotation), sin(rotation))
        let dx = (a.x - b.x) / 2, dy = (a.y - b.y) / 2
        let x = c * dx + s * dy, y = -s * dx + c * dy
        let excess = x * x / (rx * rx) + y * y / (ry * ry)
        if excess > 1 {
            rx *= excess.squareRoot()
            ry *= excess.squareRoot()
        }
        let below = rx * rx * y * y + ry * ry * x * x
        let ratio = max((rx * rx * ry * ry - below) / below, 0).squareRoot() * (large == sweep ? -1 : 1)
        let cx = ratio * rx * y / ry, cy = -ratio * ry * x / rx
        let start = atan2((y - cy) / ry, (x - cx) / rx)
        var delta = atan2((-y - cy) / ry, (-x - cx) / rx) - start
        if sweep, delta < 0 { delta += 2 * .pi }
        if !sweep, delta > 0 { delta -= 2 * .pi }

        // Quarter turns or less, each as one cubic.
        let pieces = max(Int((abs(delta) / (.pi / 2)).rounded(.up)), 1)
        let step = delta / Double(pieces)
        let k = 4 / 3 * tan(step / 4)
        let centre = CGPoint(x: c * cx - s * cy + (a.x + b.x) / 2, y: s * cx + c * cy + (a.y + b.y) / 2)
        func place(_ px: Double, _ py: Double) -> CGPoint {
            CGPoint(x: centre.x + c * rx * px - s * ry * py, y: centre.y + s * rx * px + c * ry * py)
        }
        for piece in 0..<pieces {
            let t0 = start + step * Double(piece), t1 = t0 + step
            addCurve(to: place(cos(t1), sin(t1)),
                     control1: place(cos(t0) - k * sin(t0), sin(t0) + k * cos(t0)),
                     control2: place(cos(t1) + k * sin(t1), sin(t1) - k * cos(t1)))
        }
    }
}
