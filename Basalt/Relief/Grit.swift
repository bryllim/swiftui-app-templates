import Foundation

/// The grain of the sand, made once and laid out edge to edge.
///
/// Three tiles whose sides share no factor are read together, so the pattern they make
/// between them only repeats after far more pixels than any screen has.
struct Grit: Sendable {
    /// Height of each grain above its neighbours, about -1 to 1.
    let bump: Tile
    /// Grains that lie together in small heaps, a few pixels across.
    let clump: Tile
    /// How light or dark each grain is, about -1 to 1.
    let tone: Tile
    /// A few grains in a thousand have a flat face that catches the light.
    let glint: Tile
    /// Far fewer are whole crystals, two or three pixels across, each as bright as it happens to lie.
    let spark: Tile

    static let shared = Grit()

    private init() {
        bump = Tile(side: 509, seed: 0x51, softening: 1)
        tone = Tile(side: 383, seed: 0xA7, softening: 1)
        clump = Tile(side: 443, seed: 0xD3, softening: 4)
        glint = Tile(side: 631, seed: 0x3C, softening: 0)
        spark = Tile(side: 577, seed: 0xE5, crystals: 420)
    }

    /// A square of random numbers that joins up with itself.
    struct Tile: Sendable {
        let side: Int
        let values: [Float]

        init(side: Int, seed: UInt64, softening: Int) {
            var random = Sequence64(seed: seed)
            var grid = (0..<(side * side)).map { _ in random.next() * 2 - 1 }
            for _ in 0..<softening { grid = Self.softened(grid, side: side) }
            let spread = (grid.reduce(0) { $0 + $1 * $1 } / Float(grid.count)).squareRoot()
            self.side = side
            values = softening > 0 ? grid.map { $0 / spread * 0.5 } : grid
        }

        /// Nothing, but for a scattering of crystals.
        init(side: Int, seed: UInt64, crystals: Int) {
            var random = Sequence64(seed: seed)
            var grid = [Float](repeating: 0, count: side * side)
            for _ in 0..<crystals {
                let x = Int(random.next() * Float(side)), y = Int(random.next() * Float(side)), bright = random.next()
                for (dx, dy, share) in [(0, 0, 1), (1, 0, 0.55), (0, 1, 0.45), (-1, 0, 0.2), (0, -1, 0.2), (1, 1, 0.25)] as [(Int, Int, Float)] {
                    grid[(y + dy + side) % side * side + (x + dx + side) % side] += share * bright * bright
                }
            }
            self.side = side
            values = grid
        }

        /// One grain is a little wider than one pixel.
        private static func softened(_ grid: [Float], side: Int) -> [Float] {
            var next = grid
            for y in 0..<side {
                let above = (y + side - 1) % side * side, here = y * side, below = (y + 1) % side * side
                for x in 0..<side {
                    let left = (x + side - 1) % side, right = (x + 1) % side
                    let sides = grid[above + x] + grid[below + x] + grid[here + left] + grid[here + right]
                    let corners = grid[above + left] + grid[above + right] + grid[below + left] + grid[below + right]
                    next[here + x] = grid[here + x] * 0.44 + sides * 0.1 + corners * 0.04
                }
            }
            return next
        }
    }
}

/// A repeatable run of random numbers, so the same garden is drawn the same way every time.
struct Sequence64: Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    /// 0 up to 1.
    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state >> 40) / Float(1 << 24)
    }
}

/// Smooth wandering noise with no direction, for everything larger than a grain.
struct Drift: Sendable {
    private static let side = 64
    private let lattice: [Float]

    init(seed: UInt64) {
        var random = Sequence64(seed: seed)
        lattice = (0..<(Self.side * Self.side)).map { _ in random.next() * 2 - 1 }
    }

    /// -1 to 1. One step in `x` or `y` is one bump.
    @inline(__always)
    func at(_ x: Float, _ y: Float) -> Float {
        let fx = x.rounded(.down), fy = y.rounded(.down)
        let ix = Int(fx), iy = Int(fy)
        var tx = x - fx, ty = y - fy
        tx = tx * tx * (3 - 2 * tx)
        ty = ty * ty * (3 - 2 * ty)
        let mask = Self.side - 1
        let x0 = ix & mask, x1 = (ix + 1) & mask
        let y0 = (iy & mask) * Self.side, y1 = ((iy + 1) & mask) * Self.side
        return lattice.withUnsafeBufferPointer { grid in
            mix(mix(grid[y0 + x0], grid[y0 + x1], tx), mix(grid[y1 + x0], grid[y1 + x1], tx), ty)
        }
    }
}
