import CoreGraphics
import Foundation

/// The light at the top of a page, worked out point by point at a small size and stretched. It is all
/// slow gradients, so nothing is lost, and scrolling or fading it costs no more than any other image.
enum HorizonPicture {
    /// The page it is worked out for, in points. Other widths stretch it slightly.
    static let page = CGSize(width: 393, height: 520)
    /// How far down the middle of the page the light reaches.
    private static let depth = 400.0
    private static let columns = 160
    private static let rows = 208

    static func make(isDark: Bool) -> CGImage? {
        // The lower edge of one enormous pearl hanging above the page.
        let radius = page.width * 1.15
        let centre = CGPoint(x: page.width * 0.46, y: depth - radius)
        let start = radius - depth
        let arc = (0...tableSize).map { isDark ? night(Double($0) / Double(tableSize)) : day(Double($0) / Double(tableSize)) }
        let overtones = isDark ? nightOvertones : []
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D

        var pixels = [UInt8](repeating: 255, count: columns * rows * 4)
        for row in 0..<rows {
            let y = (Double(row) + 0.5) / Double(rows) * page.height
            for column in 0..<columns {
                let x = (Double(column) + 0.5) / Double(columns) * page.width
                let place = min(max((distance(x, y, centre.x, centre.y) - start) / depth, 0), 1)
                var (red, green, blue) = arc[Int(place * Double(tableSize))]
                for overtone in overtones {
                    let reach = min(distance(x, y, overtone.x * page.width, overtone.y) / (overtone.reach * page.width), 1)
                    let fall = (1 - reach * reach) * (1 - reach * reach) * 0.16
                    red += overtone.red * fall
                    green += overtone.green * fall
                    blue += overtone.blue * fall
                }
                // The room is darker to either side, most of all to the right, away from the light.
                let side = min(distance(x, y, page.width * 0.36, 0) / (page.width * 0.86), 1)
                let turned = side * side * (3 - 2 * side)
                seed ^= seed << 13
                seed ^= seed >> 7
                seed ^= seed << 17
                // Half a step of noise hides the joins between one level and the next.
                let dither = Double(seed >> 40 & 0xFFFF) / 65_535
                let index = (row * columns + column) * 4
                for (offset, value) in [(0, red), (1, green), (2, blue)] {
                    let shown = isDark ? min(value, 1) * (1 - 0.72 * turned) : 1 - value * (0.6 + 0.5 * turned)
                    pixels[index + offset] = UInt8(min(max(shown, 0) * 255 + dither, 255))
                }
            }
        }
        return PixelImage.colour(pixels, width: columns, height: rows)
    }

    private static let tableSize = 512

    /// In the dark, light: white where the pearl faces the lamp, then blue, then rose, then nothing.
    private static func night(_ place: Double) -> (Double, Double, Double) {
        let facing = 1 - place
        let level = (pow(facing, 2.3) * (3 - 2 * facing) * 0.62 + pow(facing, 6) * 0.3) * 0.96
        let rose = bell(place, at: 0.56, width: 0.2)
        let blue = bell(place, at: 0.3, width: 0.2)
        return (level * (0.97 - 0.17 * blue), level * (0.98 - 0.2 * rose - 0.08 * blue), level * (1 - 0.12 * rose))
    }

    /// On white, what is taken away: a silver shade that opens to clear light in the middle, and a trace
    /// of nacre along its lower edge.
    private static func day(_ place: Double) -> (Double, Double, Double) {
        let silver = 0.125 * bell(place, at: 0.36, width: 0.3) + 0.02 * (1 - place)
        let rose = 0.014 * bell(place, at: 0.74, width: 0.12)
        let blue = 0.009 * bell(place, at: 0.58, width: 0.12)
        let fade = 1 - pow(place, 5)
        return ((silver * 1.03 + blue) * fade, (silver + rose + blue * 0.35) * fade, (silver * 0.92 + rose * 0.6) * fade)
    }

    /// A faint patch of colour, as nacre has. `x` and `reach` are shares of the width, `y` is points down.
    private struct Overtone {
        let x, y, reach, red, green, blue: Double
    }

    private static let nightOvertones = [
        Overtone(x: 0.02, y: 110, reach: 0.5, red: 0.8, green: 0.5, blue: 0.58),
        Overtone(x: 0.9, y: 40, reach: 0.6, red: 0.42, green: 0.66, blue: 0.6),
        Overtone(x: 0.62, y: 150, reach: 0.5, red: 0.42, green: 0.5, blue: 0.8)
    ]

    private static func bell(_ place: Double, at middle: Double, width: Double) -> Double {
        let distance = (place - middle) / width
        return exp(-distance * distance)
    }

    private static func distance(_ x: Double, _ y: Double, _ otherX: Double, _ otherY: Double) -> Double {
        ((x - otherX) * (x - otherX) + (y - otherY) * (y - otherY)).squareRoot()
    }
}
