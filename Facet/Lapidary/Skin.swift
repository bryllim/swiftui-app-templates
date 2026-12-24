import Foundation
import simd

/// The surface of uncut stone, as a block of numbers saying how much has broken away at each point in space.
///
/// Glassy stone breaks in shallow bowls that meet at sharp ridges. Measuring the distance to the nearest of some
/// scattered points gives exactly that shape; two sizes of it, with a slow swell underneath, make the whole skin.
/// The block repeats, so one of them covers every stone.
struct Skin: Sendable {
  static let side = 64
  /// How much of the stone one block covers.
  static let span: Float = 1.36
  let lost: [Float]
  static let shared = Skin()

  init() {
    let n = Skin.side
    let store = Block(n * n * n)
    let large = Skin.scatter(cells: 4, seed: 3), small = Skin.scatter(cells: 11, seed: 8), slow = Skin.scatter(cells: 3, seed: 21)
    DispatchQueue.concurrentPerform(iterations: n) { z in
      for y in 0..<n {
        for x in 0..<n {
          let p = SIMD3(Float(x), Float(y), Float(z)) / Float(n)
          let a = Skin.nearest(p, large, 4), b = Skin.nearest(p, small, 11), c = Skin.nearest(p, slow, 3)
          store.values[(z * n + y) * n + x] = max(0, 1 - a * a * 1.25) * 0.66 + max(0, 1 - b * b * 1.2) * 0.13 + max(0, 1 - c) * 0.35
        }
      }
    }
    lost = Array(UnsafeBufferPointer(start: store.values, count: n * n * n))
  }

  private final class Block: @unchecked Sendable {
    let values: UnsafeMutablePointer<Float>
    init(_ count: Int) { values = .allocate(capacity: count); values.initialize(repeating: 0, count: count) }
    deinit { values.deallocate() }
  }

  /// One point somewhere in each cell of a grid.
  private static func scatter(cells: Int, seed: UInt64) -> [SIMD3<Float>] {
    var random = SplitMix(state: seed)
    return (0..<cells * cells * cells).map { _ in [random.next(), random.next(), random.next()] }
  }

  /// Distance to the nearest scattered point, in cells, wrapping at the sides of the block.
  private static func nearest(_ p: SIMD3<Float>, _ points: [SIMD3<Float>], _ cells: Int) -> Float {
    let q = p * Float(cells), home = floor(q)
    var best: Float = 9
    for k in -1...1 { for j in -1...1 { for i in -1...1 {
      let cell = home + SIMD3(Float(i), Float(j), Float(k))
      let a = (Int(cell.x) + cells) % cells, b = (Int(cell.y) + cells) % cells, c = (Int(cell.z) + cells) % cells
      best = min(best, simd_distance_squared(q, cell + points[(c * cells + b) * cells + a]))
    } } }
    return best.squareRoot()
  }

  /// The same reading, for callers that need only one.
  @inline(__always) func at(_ p: SIMD3<Float>) -> Float {
    lost.withUnsafeBufferPointer { $0.baseAddress.map { Skin.missing(p, $0) } ?? 0 }
  }

  /// How much is missing at a point, reading between the numbers.
  @inline(__always) static func missing(_ p: SIMD3<Float>, _ block: UnsafePointer<Float>) -> Float {
    // A side of 64 lets the wrap be a mask. The large offset keeps every coordinate positive, so cutting off the
    // fraction is the same as rounding down.
    let q = p * (Float(side) / span) + 1024, m = side, mask = side - 1
    let cx = Int(q.x), cy = Int(q.y), cz = Int(q.z), f = q - SIMD3(Float(cx), Float(cy), Float(cz))
    let x = cx & mask, y = cy & mask, z = cz & mask
    let x1 = (x + 1) & mask, y1 = ((y + 1) & mask) * m, z1 = ((z + 1) & mask) * m * m, y0 = y * m, z0 = z * m * m
    let low = SIMD4(block[z0 + y0 + x], block[z0 + y1 + x], block[z1 + y0 + x], block[z1 + y1 + x])
    let high = SIMD4(block[z0 + y0 + x1], block[z0 + y1 + x1], block[z1 + y0 + x1], block[z1 + y1 + x1])
    let a = low + (high - low) * f.x
    let b = SIMD2(a.x, a.z) + (SIMD2(a.y, a.w) - SIMD2(a.x, a.z)) * f.y
    return b.x + (b.y - b.x) * f.z
  }
}
