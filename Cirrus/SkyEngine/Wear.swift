import Foundation

/// The order in which a cloud comes apart: low patches go last. Worked out once for each picture size.
enum Wear {
    private static let shared = make(CloudPlate.Finish.full.width, Int(Float(CloudPlate.Finish.full.width) * CloudPlate.high / CloudPlate.wide))

    /// Values 0...1, one for each pixel. Every cloud in use shares one size, so there is only ever one map.
    static func map(_ width: Int, _ height: Int) -> Store<Float> {
        shared.count == width * height ? shared : make(width, height)
    }

    private static func make(_ w: Int, _ h: Int) -> Store<Float> {
        let out = Store<Float>(w * h, 0)
        Parallel.rows(h) { row in
            for column in 0..<w {
                let x = Float(column) / Float(w) * 2 - 1, y = Float(row) / Float(w) * 2 - Float(h) / Float(w)
                let p = SIMD3(x * 3.4, y * 4.6, 2)
                let n = Noise.drift(p, octaves: 5, 77) * 0.62 + (0.5 - Noise.billow(p * 1.7, 78)) * 0.30
                // The heart of the cloud is where it first forms and last remains.
                let far = min(sqrt(x * x * 1.1 + y * y * 5), 1.2)
                out.at[row * w + column] = min(max(0.20 + far * 0.42 + n, 0), 1)
            }
        }
        return out
    }
}
