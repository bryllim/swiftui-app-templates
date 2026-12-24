import CoreGraphics
import Foundation

/// How bright the finished picture is in each part of the window, as the contrast rules measure it. Words choose their
/// ink from this instead of guessing from the time of day.
public struct Shade: Sendable, Equatable {
    public static let columns = 32
    public static let rows = 142
    var cells: [Float]

    init(_ cells: [Float]) { self.cells = cells }

    /// The darkest and brightest places inside a part of the window, given as shares of its width and height.
    public func range(in area: CGRect) -> ClosedRange<Float> {
        let x = Self.span(area.minX, area.maxX, Self.columns), y = Self.span(area.minY, area.maxY, Self.rows)
        var low: Float = 1, high: Float = 0
        for row in y { for column in x { low = min(low, cells[row * Self.columns + column]); high = max(high, cells[row * Self.columns + column]) } }
        return low...max(low, high)
    }

    /// The same over several parts, for words that are not all in one block.
    public func range(in areas: [CGRect]) -> ClosedRange<Float> {
        let ranges = areas.map(range)
        return (ranges.map(\.lowerBound).min() ?? 0)...(ranges.map(\.upperBound).max() ?? 1)
    }

    private static func span(_ a: CGFloat, _ b: CGFloat, _ n: Int) -> ClosedRange<Int> {
        let first = min(max(Int(a * CGFloat(n)), 0), n - 1)
        return first...min(max(Int(b * CGFloat(n)), first), n - 1)
    }

    private static let lines: [Float] = (0..<256).map { let v = Float($0) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }

    /// Lays a premultiplied picture over the cells, averaging a few of its pixels in each. `place` is in shares of the window.
    mutating func cover(with pixels: Pixels, width: Int, height: Int, place: CGRect) {
        func line(_ value: UInt8, _ a: Float) -> Float { Self.lines[min(Int(Float(value) / a + 0.5), 255)] }
        for row in 0..<Self.rows {
            for column in 0..<Self.columns {
                var light: Float = 0, solid: Float = 0
                for s in 0..<4 {
                    let x = (CGFloat(column) + (CGFloat(s % 2) + 0.5) / 2) / CGFloat(Self.columns), y = (CGFloat(row) + (CGFloat(s / 2) + 0.5) / 2) / CGFloat(Self.rows)
                    let u = Int((x - place.minX) / place.width * CGFloat(width)), v = Int((y - place.minY) / place.height * CGFloat(height))
                    guard u >= 0, v >= 0, u < width, v < height else { continue }
                    let i = (v * width + u) * 4, a = Float(pixels[i + 3]) / 255
                    guard a > 0.004 else { continue }
                    light += (0.2126 * line(pixels[i], a) + 0.7152 * line(pixels[i + 1], a) + 0.0722 * line(pixels[i + 2], a)) * a
                    solid += a
                }
                let i = row * Self.columns + column
                cells[i] = cells[i] * (1 - solid / 4) + light / 4
            }
        }
    }
}
