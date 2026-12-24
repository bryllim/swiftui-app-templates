import CoreGraphics
import Foundation
import simd

/// An object's outline, filled in flat white. It needs none of the slow work a photograph does,
/// so it can hold the photograph's place while that is taken.
public enum Silhouette {
    /// Samples across each pixel, so that edges come out smooth.
    private static let fine = 3

    /// The same size as the photograph of the same shot, with the object in the same place.
    public static func image(of prop: Prop, in shot: Shot) -> CGImage? {
        let (radius, height) = Framing.measure(prop)
        let mesh = Mesh(prop.parts, detail: radius / 44)
        let lens = Framing(mesh, radius: radius, height: height, pitch: prop.pitch).lens(for: shot, mesh), turn = Turn(shot.yaw)
        let width = Int(shot.frame.width + 2 * shot.margin), rows = Int(shot.frame.height + 2 * shot.margin)
        guard width > 0, rows > 0 else { return nil }
        let points = mesh.vertices.map { vertex in
            let p = lens.project(turn.apply(vertex.at))
            return V2(p.x, p.y) * Float(fine)
        }
        // Core Graphics can fill this too, but takes seconds over thousands of overlapping triangles in one path.
        var covered = [UInt8](repeating: 0, count: width * fine * rows * fine)
        covered.withUnsafeMutableBufferPointer { covered in
            for t in mesh.triangles { fill(points[Int(t.x)], points[Int(t.y)], points[Int(t.z)], covered, width * fine, rows * fine) }
        }
        return image(covered, width, rows)
    }

    /// Marks every sample whose middle is inside the triangle, a row at a time.
    private static func fill(_ a: V2, _ b: V2, _ c: V2, _ covered: UnsafeMutableBufferPointer<UInt8>, _ width: Int, _ height: Int) {
        let top = max(Int((min(a.y, b.y, c.y) - 0.5).rounded(.up)), 0), bottom = min(Int((max(a.y, b.y, c.y) - 0.5).rounded(.down)), height - 1)
        guard top <= bottom else { return }
        for row in top...bottom {
            let y = Float(row) + 0.5
            var left = Float.infinity, right = -Float.infinity
            for (p, q) in [(a, b), (b, c), (c, a)] where min(p.y, q.y) <= y && max(p.y, q.y) >= y && p.y != q.y {
                let x = p.x + (q.x - p.x) * (y - p.y) / (q.y - p.y)
                (left, right) = (min(left, x), max(right, x))
            }
            let from = max(left - 0.5, 0).rounded(.up), to = min(right - 0.5, Float(width - 1)).rounded(.down)
            guard from <= to else { continue }
            for column in Int(from)...Int(to) { covered[row * width + column] = 1 }
        }
    }

    private static func image(_ covered: [UInt8], _ width: Int, _ rows: Int) -> CGImage? {
        // White that has been multiplied by its own opacity is the opacity in all four channels.
        var pixels = [UInt32](repeating: 0, count: width * rows)
        for y in 0..<rows {
            for x in 0..<width {
                var count = 0
                for down in 0..<fine {
                    let start = (y * fine + down) * width * fine + x * fine
                    for across in 0..<fine { count += Int(covered[start + across]) }
                }
                pixels[y * width + x] = UInt32(count * 255 / (fine * fine)) * 0x01010101
            }
        }
        let data = pixels.withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
