import CoreGraphics
import Foundation
import simd

/// The shadow a stone throws on the surface it lies on, and the light it throws into that shadow.
///
/// Nothing here is painted. One hard lamp is hung up and to the left; its rays are sent through the stone and wherever
/// they land on the surface behind, they are added up. What the stone keeps from arriving is the shadow, and what it
/// bends into a few bright places, slightly parted into colours, is the caustic.
extension Shot {
  /// The picture of the surface spans this many units either side of the stone's middle.
  public static let castReach: Float = 2.5
  /// The way the lamp's light travels, how wide a beam of it is followed, how far behind the stone the surface lies,
  /// and how much darker full shadow is.
  static let sun: SIMD3<Float> = [0.24, -0.27, -1.0], sunWidth: Float = 1.5, surface: Float = -0.86, shadeDepth: Float = 0.17

  /// - Parameter ground: the surface's own brightness, so light and shade can be mixed to sit on it exactly.
  public func cast(side: Int, rays: Int, ground: Float) -> CGImage? {
    guard side > 0, rays > 0 else { return nil }
    let shells = self.shells(), walls = shells.map(\.walls)
    defer { withExtendedLifetime(shells) {} }
    let murk = self.murk
    let tracer = Tracer(murk: murk, studio: .white, exposure: 1, passing: lamp, passingPower: 0, edgeWidth: 0, bounces: 7, isDraft: true)
    let way = simd_normalize(Self.sun), surface = Self.surface
    let right = simd_normalize(simd_cross(way, [0, 1, 0])), up = simd_cross(right, way)
    let across = Int(Float(rays).squareRoot()), wide = Self.sunWidth
    let scale = Float(side) / (2 * Self.castReach)
    let each = Self.raysPerCell(across: across, side: side)
    let lanes = 16
    let landings = Landings(lanes: lanes, cells: side * side)
    DispatchQueue.concurrentPerform(iterations: lanes) { lane in
      let sheet = landings.sheets[lane]
      func land(_ p: SIMD3<Float>, _ d: SIMD3<Float>, _ amount: SIMD3<Float>) {
        guard d.z < -0.12 else { return }
        let q = p + d * ((surface - p.z) / d.z)
        let x = (q.x + Self.castReach) * scale - 0.5, y = (Self.castReach - q.y) * scale - 0.5
        guard x >= 0, y >= 0, x < Float(side - 1), y < Float(side - 1) else { return }
        let ix = Int(x), iy = Int(y), fx = x - Float(ix), fy = y - Float(iy), i = iy * side + ix
        sheet[i] += amount * ((1 - fx) * (1 - fy)); sheet[i + 1] += amount * (fx * (1 - fy))
        sheet[i + side] += amount * ((1 - fx) * fy); sheet[i + side + 1] += amount * (fx * fy)
      }
      var j = lane
      while j < across {
        for i in 0..<across {
          // Scrambled, because anything regular comes out the other side of a facet as a row of stripes.
          var mixed = UInt32(truncatingIfNeeded: i &* 73_856_093 ^ j &* 19_349_663)
          mixed = (mixed ^ (mixed >> 15)) &* 0x2C1B_3C6D
          mixed = (mixed ^ (mixed >> 12)) &* 0x297A_2D39
          mixed ^= mixed >> 15
          let jitter = Float(mixed & 1023) / 1024, other = Float((mixed >> 10) & 1023) / 1024
          let u = (Float(i) + jitter) / Float(across) * 2 - 1, v = (Float(j) + other) / Float(across) * 2 - 1
          let start = (right * u + up * v) * wide - way * 6
          for wall in walls {
            guard let hit = tracer.enter(wall, start, way) else { continue }
            let p = start + way * hit.t, n = wall.normal[hit.face].xyz, cosIn = -simd_dot(way, n)
            land(p, way, SIMD3(repeating: -1))
            // Ground glass spreads what comes through so widely that it leaves nothing but shadow.
            guard wall.polish[hit.face] > 0.5 else { break }
            for c in 0..<3 {
              // A lamp's own spread of colour is wider than the camera needs, so the caustic shows it.
              let index = Tracer.index + Tracer.dispersion * 1.5 * (Float(c - 1) + (Float(mixed >> 22) / 1024 - 0.5)) * 0.5
              let cosT = (1 - (1 - cosIn * cosIn) / (index * index)).squareRoot()
              var tint = SIMD3<Float>.zero; tint[c] = 1
              tracer.scatter(wall, from: p, towards: way / index + n * (cosIn / index - cosT), index: index) { land($0, $1, tint * $2 * 0.84) }
            }
            break
          }
        }
        j += lanes
      }
    }
    return Self.layer(landings.sum(side: side, each: each), side: side, ground: ground, room: room)
  }

  /// How many rays each cell of the surface would receive if the stone were not there.
  static func raysPerCell(across: Int, side: Int) -> Float {
    pow(Float(across) / (2 * sunWidth) / (Float(side) / (2 * castReach)), 2) * abs(simd_normalize(sun).z)
  }

  /// Turns light received into a picture that can be laid over a flat ground of known brightness.
  private static func layer(_ light: [SIMD3<Float>], side: Int, ground: Float, room: Room) -> CGImage? {
    var bytes = [UInt8](repeating: 0, count: side * side * 4)
    for i in light.indices {
      // Far from the middle everything fades to nothing, so the picture has no edge.
      let x = Float(i % side) / Float(side) * 2 - 1, y = Float(i / side) / Float(side) * 2 - 1
      let hold = 1 - smooth(0.62, 0.98, (x * x + y * y).squareRoot())
      let e = light[i] * hold
      let target: SIMD3<Float>
      if room == .white {
        let shade = simd_min(e, .zero) * shadeDepth, shine = simd_max(e, .zero)
        target = simd_clamp(SIMD3(repeating: ground) * (1 + shade) + shine / (shine + 1.5) * 0.34, .zero, .one)
      } else {
        let shine = simd_max(e, .zero)
        target = shine / (shine + 1.9) * 0.42 + ground
      }
      // The thinnest layer that turns the ground into the target.
      let less = (ground - target) / max(ground, 0.004), more = (target - ground) / max(1 - ground, 0.004)
      let a = min(1, max(simd_reduce_max(less), simd_reduce_max(more), 0))
      let noise = a > 0 ? (Float((i &* 73 &+ (i / side) &* 151) & 63) / 64 - 0.5) : 0
      let ink = simd_clamp((target - (1 - a) * ground) * 255 + 0.5 + noise, .zero, SIMD3(repeating: a * 255))
      bytes[i * 4] = UInt8(ink.x); bytes[i * 4 + 1] = UInt8(ink.y); bytes[i * 4 + 2] = UInt8(ink.z); bytes[i * 4 + 3] = UInt8(a * 255)
    }
    return Film.picture(bytes, side: side)
  }
}

/// Where rays landed, one sheet to a thread so that none of them waits for another.
private final class Landings: @unchecked Sendable {
  let sheets: [UnsafeMutablePointer<SIMD3<Float>>], cells: Int
  init(lanes: Int, cells: Int) {
    self.cells = cells
    sheets = (0..<lanes).map { _ in let p = UnsafeMutablePointer<SIMD3<Float>>.allocate(capacity: cells); p.initialize(repeating: .zero, count: cells); return p }
  }
  deinit { sheets.forEach { $0.deallocate() } }

  /// Adds the sheets up and softens them by about the size of the lamp.
  func sum(side: Int, each: Float) -> [SIMD3<Float>] {
    var out = [SIMD3<Float>](repeating: .zero, count: cells)
    for sheet in sheets { for i in 0..<cells { out[i] += sheet[i] } }
    // The dark parts are averaged widely, the bright lines narrowly: a big shadow has a soft edge, a caustic does not.
    let r = max(1, side / 160), wide = max(2, side / 20)
    let shade = Self.blur(Self.blur(out.map { simd_min($0, .zero) / each }, side, wide), side, wide)
    let shine = Self.blur(out.map { simd_max($0, .zero) / each }, side, r)
    return zip(shade, shine).map { $0 + $1 }
  }

  /// A running average along rows and then columns, whose cost does not depend on how wide it is.
  private static func blur(_ source: [SIMD3<Float>], _ n: Int, _ r: Int) -> [SIMD3<Float>] {
    var a = source, b = source
    for (step, line) in [(1, n), (n, 1)] {
      for k in 0..<n {
        var sum = SIMD3<Float>.zero
        for i in -r..<n {
          if i + r < n { sum += a[k * line + (i + r) * step] }
          if i - r - 1 >= 0 { sum -= a[k * line + (i - r - 1) * step] }
          if i >= 0 { b[k * line + i * step] = sum / Float(2 * r + 1) }
        }
      }
      swap(&a, &b)
    }
    return a
  }
}
