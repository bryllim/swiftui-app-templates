import CoreGraphics
import Foundation

/// Fills a bitmap with the glass itself, pixel by pixel.
///
/// The optics are smooth everywhere except towards the rim, so they are worked out on a coarse polar grid that
/// crowds towards the edge, and every pixel is read from between its points.
enum GlassBody {
    static func draw(_ form: GlassForm, _ optics: GlassOptics, center: CGPoint, radius: Double, into context: CGContext) {
        guard let base = context.data else { return }
        let width = context.width, height = context.height, rowBytes = context.bytesPerRow
        let isSmall = radius < 60
        let rings = isSmall ? 18 : 34, spokes = isSmall ? 28 : 48, turns = 360, depths = 512

        // Red, green and blue at every crossing, one spoke repeated at the end so nothing has to wrap.
        var grid = [Float](repeating: 0, count: (rings + 1) * (spokes + 1) * 3)
        for ring in 0...rings {
            let depth = 1 - pow(1 - Double(ring) / Double(rings), 1.7)
            for spoke in 0...spokes {
                let color = optics.color(depth: depth, angle: Double(spoke % spokes) / Double(spokes) * 2 * .pi)
                let at = (ring * (spokes + 1) + spoke) * 3
                grid[at] = Float(color.x)
                grid[at + 1] = Float(color.y)
                grid[at + 2] = Float(color.z)
            }
        }
        // Edge and grid positions looked up rather than worked out again for each pixel.
        var edges = [Float](repeating: 0, count: turns + 2)
        for turn in 0..<(turns + 2) { edges[turn] = Float(form.reach(Double(turn) / Double(turns) * 2 * .pi) * radius) }
        var ringAt = [Float](repeating: 0, count: depths + 1)
        for step in 0...depths { ringAt[step] = Float((1 - pow(1 - Double(step) / Double(depths), 1 / 1.7)) * Double(rings)) }

        let reach = Double(edges.max() ?? 0) + 2
        let top = max(0, Int(center.y - reach)), bottom = min(height, Int(center.y + reach) + 1)
        let left = max(0, Int(center.x - reach)), right = min(width, Int(center.x + reach) + 1)
        guard top < bottom, left < right else { return }
        let toTurn = Float(turns) / (2 * .pi), toSpoke = Float(spokes) / (2 * .pi), stride = spokes + 1
        let middleX = Float(center.x), middleY = Float(center.y)

        grid.withUnsafeBufferPointer { grid in edges.withUnsafeBufferPointer { edges in ringAt.withUnsafeBufferPointer { ringAt in
            for y in top..<bottom {
                var pixel = base.advanced(by: y * rowBytes + left * 4).assumingMemoryBound(to: UInt8.self)
                let dy = Float(y) + 0.5 - middleY
                for x in left..<right {
                    defer { pixel += 4 }
                    let dx = Float(x) + 0.5 - middleX
                    let distance = (dx * dx + dy * dy).squareRoot()
                    var angle = atan2f(dy, dx)
                    if angle < 0 { angle += 2 * .pi }
                    let turn = angle * toTurn, turnLow = Int(turn), turnShare = turn - Float(turnLow)
                    let edge = edges[turnLow] + (edges[turnLow + 1] - edges[turnLow]) * turnShare
                    let cover = edge - distance + 0.5
                    if cover <= 0 { continue }

                    let depth = distance < edge ? distance / edge : 1
                    let ring = ringAt[Int(depth * Float(depths))], spoke = angle * toSpoke
                    let ringLow = ring < Float(rings) ? Int(ring) : rings - 1, spokeLow = min(Int(spoke), spokes - 1)
                    let ringShare = ring - Float(ringLow), spokeShare = spoke - Float(spokeLow)
                    let a = (ringLow * stride + spokeLow) * 3, b = a + 3, c = a + stride * 3, d = c + 3
                    let wa = (1 - ringShare) * (1 - spokeShare), wb = (1 - ringShare) * spokeShare
                    let wc = ringShare * (1 - spokeShare), wd = ringShare * spokeShare
                    let alpha: Float = cover < 1 ? cover : 1
                    let under = 1 - alpha
                    let red = grid[a] * wa + grid[b] * wb + grid[c] * wc + grid[d] * wd
                    let green = grid[a + 1] * wa + grid[b + 1] * wb + grid[c + 1] * wc + grid[d + 1] * wd
                    let blue = grid[a + 2] * wa + grid[b + 2] * wb + grid[c + 2] * wc + grid[d + 2] * wd
                    pixel[0] = byte(red * 255 * alpha + Float(pixel[0]) * under)
                    pixel[1] = byte(green * 255 * alpha + Float(pixel[1]) * under)
                    pixel[2] = byte(blue * 255 * alpha + Float(pixel[2]) * under)
                    pixel[3] = byte(255 * alpha + Float(pixel[3]) * under)
                }
            }
        } } }
    }

    private static func byte(_ value: Float) -> UInt8 {
        value <= 0 ? 0 : value >= 255 ? 255 : UInt8(value + 0.5)
    }
}
