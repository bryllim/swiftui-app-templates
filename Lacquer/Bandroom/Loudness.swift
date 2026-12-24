import Foundation

/// Loudness as broadcasters measure it (ITU-R BS.1770): weighted for the ear, averaged over the parts that are not near-silent.
public enum Loudness {
    /// In LUFS.
    public static func integrated(_ left: UnsafePointer<Float>, _ right: UnsafePointer<Float>, count: Int) -> Double {
        let step = Int(0.1 * sampleRate), blocks = count / step
        guard blocks > 4 else { return -70 }
        var power = [Double](repeating: 0, count: blocks)
        for channel in [left, right] {
            var shelf = Biquad(b: (1.530_841_2, -2.650_979_9, 1.169_079_0), a: (-1.663_655_1, 0.712_595_4))
            var rumble = Biquad(b: (1, -2, 1), a: (-1.989_169_7, 0.989_199_0))
            for block in 0..<blocks {
                var sum = 0.0
                for index in block * step..<(block + 1) * step {
                    let y = rumble.run(shelf.run(Double(channel[index])))
                    sum += y * y
                }
                power[block] += sum / Double(step)
            }
        }
        // Blocks of 400 ms, a new one every 100 ms.
        let windows = (0...(blocks - 4)).map { power[$0..<$0 + 4].reduce(0, +) / 4 }
        func level(_ power: Double) -> Double { -0.691 + 10 * log10(max(power, 1e-12)) }
        let loud = windows.filter { level($0) > -70 }
        guard !loud.isEmpty else { return -70 }
        let gate = level(loud.reduce(0, +) / Double(loud.count)) - 10
        let kept = loud.filter { level($0) > gate }
        return level(kept.reduce(0, +) / Double(max(kept.count, 1)))
    }

    private struct Biquad {
        let b: (Double, Double, Double), a: (Double, Double)
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        init(b: (Double, Double, Double), a: (Double, Double)) { (self.b, self.a) = (b, a) }

        mutating func run(_ x: Double) -> Double {
            let y = b.0 * x + b.1 * x1 + b.2 * x2 - a.0 * y1 - a.1 * y2
            (x2, x1, y2, y1) = (x1, x, y1, y)
            return y
        }
    }
}
