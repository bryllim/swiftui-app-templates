import CoreGraphics
import CoreText
import Foundation

/// Words and figures cut into a ring, kept as a straight strip that runs once round it, clockwise from the top.
public final class Engraving: Sendable {
    public struct Label: Sendable, Hashable {
        public var text: String
        /// Where the middle of the words sits, as a share of a turn.
        public var place: Double

        public init(_ text: String, at place: Double) { (self.text, self.place) = (text, place) }
    }

    let ink: Bench<UInt8>
    let width: Int
    let height: Int
    let low: Float
    let high: Float

    /// - Parameters:
    ///   - band: The radii the strip lies between, in outer radii of the largest ring.
    ///   - font: At any size. Its capitals are fitted to the band.
    public init(_ labels: [Label], band: ClosedRange<Double>, font: CTFont, tracking: Double = 0.06) {
        let height = 40, middle = (band.lowerBound + band.upperBound) / 2
        // Square cells, so that letters keep their shape round the ring.
        let width = Int((2 * Double.pi * middle / (band.upperBound - band.lowerBound) * Double(height)).rounded())
        var cells = [UInt8](repeating: 0, count: width * height)
        let size = Double(height) * 0.86 / (Double(CTFontGetCapHeight(font)) / Double(CTFontGetSize(font)))
        let face = CTFontCreateCopyWithAttributes(font, size, nil, nil)
        cells.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            context.setFillColor(gray: 1, alpha: 1)
            for label in labels {
                let attributes = [kCTFontAttributeName: face, kCTKernAttributeName: size * tracking, kCTForegroundColorFromContextAttributeName: true] as CFDictionary
                guard let words = CFAttributedStringCreate(nil, label.text as CFString, attributes) else { continue }
                let line = CTLineCreateWithAttributedString(words)
                let length = CTLineGetTypographicBounds(line, nil, nil, nil)
                let start = label.place * Double(width) - length / 2
                // Words across the join are drawn at both ends of the strip.
                for x in [start, start + Double(width), start - Double(width)] where x < Double(width) && x + length > 0 {
                    context.textPosition = CGPoint(x: x, y: Double(height) * 0.07)
                    CTLineDraw(line, context)
                }
            }
        }
        ink = Bench(cells)
        (self.width, self.height, low, high) = (width, height, Float(band.lowerBound), Float(band.upperBound))
    }
}
