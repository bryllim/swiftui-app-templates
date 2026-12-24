/// A repeatable run of random numbers. The same seed always gives the same music.
struct Chance {
    private var state: UInt64

    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    /// 0 up to 1.
    mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / Double(1 << 53)
    }

    /// Evenly spread either side of nought.
    mutating func swing(_ size: Double) -> Double { (next() - 0.5) * 2 * size }

    mutating func chance(_ odds: Double) -> Bool { next() < odds }

    mutating func pick<T>(_ options: [T], or fallback: T) -> T {
        options.isEmpty ? fallback : options[min(Int(next() * Double(options.count)), options.count - 1)]
    }
}
