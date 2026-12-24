import SwiftUI

/// Reads SVG path data (the `d` attribute) into a `Path`, so artwork can be pasted
/// straight from a drawing tool. Supports every command: M L H V C S Q T A Z, absolute
/// and relative. Unreadable data ends the path early instead of failing.
struct SVGPath {
    private var scanner: NumberScanner
    private var path = Path()
    private var current = CGPoint.zero
    private var start = CGPoint.zero
    /// Reflected by the shorthand curves S and T.
    private var lastControl: CGPoint?
    private var previousCommand: Character = " "

    static func path(_ data: String) -> Path {
        var parser = SVGPath(scanner: NumberScanner(data))
        parser.run()
        return parser.path
    }

    private init(scanner: NumberScanner) {
        self.scanner = scanner
    }

    private mutating func run() {
        var command: Character?
        while !scanner.isAtEnd {
            if let next = scanner.command() {
                command = next
            } else if command == "M" {
                command = "L" // Extra pairs after a move are lines, per the specification.
            } else if command == "m" {
                command = "l"
            }
            guard let active = command, apply(active) else { return }
            previousCommand = active
        }
    }

    private mutating func apply(_ command: Character) -> Bool {
        let relative = command.isLowercase
        switch command.uppercased() {
        case "M":
            guard let point = point(relative) else { return false }
            path.move(to: point)
            (current, start, lastControl) = (point, point, nil)
        case "L":
            guard let point = point(relative) else { return false }
            line(to: point)
        case "H":
            guard let x = scanner.number() else { return false }
            line(to: CGPoint(x: relative ? current.x + x : x, y: current.y))
        case "V":
            guard let y = scanner.number() else { return false }
            line(to: CGPoint(x: current.x, y: relative ? current.y + y : y))
        case "C":
            guard let first = point(relative), let second = point(relative), let end = point(relative) else { return false }
            curve(to: end, first, second)
        case "S":
            guard let second = point(relative), let end = point(relative) else { return false }
            curve(to: end, reflected(ifPrevious: "CS"), second)
        case "Q":
            guard let control = point(relative), let end = point(relative) else { return false }
            quad(to: end, control)
        case "T":
            guard let end = point(relative) else { return false }
            quad(to: end, reflected(ifPrevious: "QT"))
        case "A":
            guard let rx = scanner.number(), let ry = scanner.number(), let rotation = scanner.number(),
                  let large = scanner.flag(), let sweep = scanner.flag(), let end = point(relative) else { return false }
            arc(to: end, radii: CGSize(width: abs(rx), height: abs(ry)), rotation: rotation * .pi / 180,
                large: large, sweep: sweep)
        case "Z":
            path.closeSubpath()
            (current, lastControl) = (start, nil)
        default:
            return false
        }
        return true
    }

    private mutating func point(_ relative: Bool) -> CGPoint? {
        guard let x = scanner.number(), let y = scanner.number() else { return nil }
        return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
    }

    private func reflected(ifPrevious commands: String) -> CGPoint {
        guard commands.contains(previousCommand.uppercased()), let lastControl else { return current }
        return CGPoint(x: 2 * current.x - lastControl.x, y: 2 * current.y - lastControl.y)
    }

    private mutating func line(to point: CGPoint) {
        path.addLine(to: point)
        (current, lastControl) = (point, nil)
    }

    private mutating func curve(to end: CGPoint, _ first: CGPoint, _ second: CGPoint) {
        path.addCurve(to: end, control1: first, control2: second)
        (current, lastControl) = (end, second)
    }

    private mutating func quad(to end: CGPoint, _ control: CGPoint) {
        path.addQuadCurve(to: end, control: control)
        (current, lastControl) = (end, control)
    }

    /// Endpoint-to-centre conversion from the SVG specification, appendix B.2.4.
    private mutating func arc(to end: CGPoint, radii: CGSize, rotation: CGFloat, large: Bool, sweep: Bool) {
        guard radii.width > 0, radii.height > 0, end != current else { return line(to: end) }
        let half = CGPoint(x: (current.x - end.x) / 2, y: (current.y - end.y) / 2)
        let unrotated = half.applying(CGAffineTransform(rotationAngle: -rotation))
        let overshoot = pow(unrotated.x / radii.width, 2) + pow(unrotated.y / radii.height, 2)
        let scale = max(1, overshoot.squareRoot())
        let (rx, ry) = (radii.width * scale, radii.height * scale)

        let numerator = rx * rx * ry * ry - rx * rx * unrotated.y * unrotated.y - ry * ry * unrotated.x * unrotated.x
        let denominator = rx * rx * unrotated.y * unrotated.y + ry * ry * unrotated.x * unrotated.x
        let factor = (large == sweep ? -1.0 : 1.0) * max(0, numerator / denominator).squareRoot()
        let centre = CGPoint(x: factor * rx * unrotated.y / ry, y: -factor * ry * unrotated.x / rx)

        let from = atan2((unrotated.y - centre.y) / ry, (unrotated.x - centre.x) / rx)
        let to = atan2((-unrotated.y - centre.y) / ry, (-unrotated.x - centre.x) / rx)
        let transform = CGAffineTransform(translationX: (current.x + end.x) / 2, y: (current.y + end.y) / 2)
            .rotated(by: rotation).translatedBy(x: centre.x, y: centre.y).scaledBy(x: rx, y: ry)
        // In SwiftUI's flipped coordinates, SVG's positive sweep is "not clockwise".
        path.addArc(center: .zero, radius: 1, startAngle: .radians(from), endAngle: .radians(to),
                    clockwise: !sweep, transform: transform)
        (current, lastControl) = (end, nil)
    }
}

/// Splits path data into commands and numbers. Path data may run numbers together
/// ("1.5.5-3" is three of them), which rules out splitting on separators.
private struct NumberScanner {
    private let characters: [Character]
    private var index = 0

    init(_ text: String) {
        characters = Array(text)
    }

    var isAtEnd: Bool {
        mutating get {
            skipSeparators()
            return index >= characters.count
        }
    }

    mutating func command() -> Character? {
        skipSeparators()
        guard index < characters.count, "MmLlHhVvCcSsQqTtAaZz".contains(characters[index]) else { return nil }
        index += 1
        return characters[index - 1]
    }

    /// Arc flags are single digits that may touch the next number.
    mutating func flag() -> Bool? {
        skipSeparators()
        guard index < characters.count, "01".contains(characters[index]) else { return nil }
        index += 1
        return characters[index - 1] == "1"
    }

    mutating func number() -> CGFloat? {
        skipSeparators()
        var text = ""
        var hasPoint = false, hasExponent = false
        while index < characters.count {
            let character = characters[index]
            let startsPart = text.isEmpty || text.last == "e"
            if character.isASCII, character.isNumber {
                text.append(character)
            } else if (character == "-" || character == "+") && startsPart {
                text.append(character)
            } else if character == ".", !hasPoint, !hasExponent {
                hasPoint = true
                text.append(character)
            } else if character == "e" || character == "E", !hasExponent, !text.isEmpty {
                hasExponent = true
                text.append("e")
            } else {
                break
            }
            index += 1
        }
        return Double(text).map { CGFloat($0) }
    }

    private mutating func skipSeparators() {
        while index < characters.count, characters[index].isWhitespace || characters[index] == "," { index += 1 }
    }
}
