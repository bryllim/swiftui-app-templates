import Foundation
import simd

/// The shapes a stone can be cut to. All are about two units across, table towards +z, with the widest line at z = 0.
public enum Cut: String, Sendable, CaseIterable, Codable {
  case round, cushion, pear, emerald, hexagon, kite

  /// The faces in the order they are earned. A cutter opens a window on top first and then works round the stone, so
  /// the table comes first and the rest follow by their bearing. Half way through, one side is a jewel and the
  /// other is still a rock, which is a far better picture of half a deck than a stone that is evenly dull.
  public var facets: [Plane] { Cut.library[self] ?? [] }
  /// The narrow band round the widest part. It is ground with the rough and polished with the last face.
  public var girdle: [Plane] { Cut.girdles[self] ?? [] }

  /// Every corner of the finished stone.
  public var corners: [SIMD3<Float>] { Cut.corners[self] ?? [] }

  private static let corners = Dictionary(uniqueKeysWithValues: Cut.allCases.map { cut in
    (cut, Solid(planes: cut.facets + cut.girdle).faces.flatMap(\.corners))
  })
  private static let library = Dictionary(uniqueKeysWithValues: Cut.allCases.map { ($0, Cut.inOrder($0.build().facets)) })
  private static let girdles = Dictionary(uniqueKeysWithValues: Cut.allCases.map { ($0, $0.build().girdle) })

  private static func inOrder(_ facets: [Plane]) -> [Plane] {
    /// Turns round the stone, starting low on the left, where the light falls first.
    func bearing(_ plane: Plane) -> Float {
      let turn = atan2(plane.normal.y, plane.normal.x) / (2 * .pi) + 0.47
      return turn - floor(turn)
    }
    let table = facets.prefix(1)
    // Steeper faces wait for the ones they lean on, as they would on the wheel.
    let rest = facets.dropFirst().enumerated().sorted { a, b in
      let x = (bearing(a.element) * 12).rounded(.down), y = (bearing(b.element) * 12).rounded(.down)
      return x == y ? a.offset < b.offset : x < y
    }
    return table + rest.map(\.element)
  }

  private func build() -> (facets: [Plane], girdle: [Plane]) {
    switch self {
    case .round:
      Brilliant(count: 8, table: 0.56, crown: 0.158, pavilion: 0.862) { [cos($0), sin($0)] }.build()
    case .cushion:
      Brilliant(count: 8, table: 0.56, crown: 0.17, pavilion: 0.85) { angle in
        // A square drawn with soft corners: a circle in a higher power.
        let c = cos(angle), s = sin(angle), power: Float = 3.0
        let radius = pow(pow(abs(c), power) + pow(abs(s), power), -1 / power)
        return SIMD2(c, s) * radius * 0.92
      }.build()
    case .pear:
      Brilliant(count: 8, table: 0.54, crown: 0.16, pavilion: 0.80) { angle in
        // The point sits at the top of the outline; below it the shape closes into a half circle.
        let turned = angle - .pi / 2
        let y = cos(turned), x = -sin(turned)
        let narrowing: Float = y > 0 ? 1 - 0.52 * pow(y, 1.6) : 1
        return SIMD2(x * 0.84 * narrowing, y > 0 ? y * 1.28 - 0.18 : y * 0.84 - 0.18)
      }.build()
    case .emerald:
      Steps(outline: Steps.cornered(width: 0.78, height: 1.08, corner: 0.27),
            crown: [(0.86, 0.075), (0.74, 0.135), (0.62, 0.165)], pavilion: [(0.80, 0.24), (0.52, 0.50), (0.0, 0.74)]).build()
    case .hexagon:
      Hexagon().build()
    case .kite:
      Steps(outline: [[0, 1.18], [0.80, 0.16], [0, -0.98], [-0.80, 0.16]],
            crown: [(0.84, 0.10), (0.58, 0.19)], pavilion: [(0.74, 0.27), (0.40, 0.55), (0.0, 0.74)]).build()
    }
  }
}

/// The classic arrangement of kites, stars and halves, on any convex outline.
struct Brilliant {
  let count: Int
  /// Size of the table, and heights of the crown and pavilion, relative to a stone of radius one.
  let table: Float, crown: Float, pavilion: Float
  let outline: (Float) -> SIMD2<Float>

  private let belt: Float = 0.022
  private let starReach: Float = 0.52, halfReach: Float = 0.78

  init(count: Int, table: Float, crown: Float, pavilion: Float, outline: @escaping (Float) -> SIMD2<Float>) {
    self.count = count; self.table = table; self.crown = crown * 1.9; self.pavilion = pavilion; self.outline = outline
  }

  func build() -> (facets: [Plane], girdle: [Plane]) {
    let step = 2 * Float.pi / Float(count)
    func edge(_ k: Float, _ z: Float) -> SIMD3<Float> { SIMD3(outline(k * step + step / 2), z) }
    func along(_ k: Float) -> SIMD3<Float> { simd_normalize(edge(k + 0.02, 0) - edge(k - 0.02, 0)) }
    let culet = SIMD3<Float>(0, 0, -pavilion - belt)
    let ks = (0..<count).map(Float.init)
    // Each main face holds the outline's tangent at its own point, which is what keeps it flat whatever the outline.
    let tops = ks.map { edge($0, 0) * table + [0, 0, crown] }
    let bezels = ks.indices.map { i in Plane(edge(ks[i], belt), edge(ks[i], belt) + along(ks[i]), tops[i]) }
    let mains = ks.indices.map { i in Plane(edge(ks[i], -belt), edge(ks[i], -belt) + along(ks[i]), culet) }
    var stars: [Plane] = [], uppers: [Plane] = [], lowers: [Plane] = []
    for i in ks.indices {
      let next = (i + 1) % count, middle = ks[i] + 0.5
      let star = Self.meet(bezels[i], bezels[next], height: belt + (crown - belt) * (1 - starReach))
      stars.append(Plane(tops[i], tops[next], star))
      uppers.append(Plane(edge(ks[i], belt), edge(middle, belt), star))
      uppers.append(Plane(edge(ks[i] + 1, belt), edge(middle, belt), star))
      let low = Self.meet(mains[i], mains[next], height: -belt - pavilion * halfReach)
      lowers.append(Plane(edge(ks[i], -belt), edge(middle, -belt), low))
      lowers.append(Plane(edge(ks[i] + 1, -belt), edge(middle, -belt), low))
    }
    let fine = 31
    let girdle = (0..<fine).map { i in
      let k = Float(i) * Float(count) / Float(fine)
      let a = edge(k, 0), t = along(k)
      return Plane(a, a + t, a + [0, 0, 1])
    }
    let table = [Plane(normal: [0, 0, 1], offset: crown)]
    return (table + interleave(bezels, mains) + stars + interleave(uppers, lowers), girdle)
  }

  /// The point at a given height on the line where two faces meet.
  static func meet(_ a: Plane, _ b: Plane, height: Float) -> SIMD3<Float> {
    let det = a.normal.x * b.normal.y - a.normal.y * b.normal.x
    let p = a.offset - a.normal.z * height, q = b.offset - b.normal.z * height
    return [(p * b.normal.y - q * a.normal.y) / det, (a.normal.x * q - b.normal.x * p) / det, height]
  }
}

/// Rows of long faces parallel to the outline: emerald and kite.
struct Steps {
  let outline: [SIMD2<Float>]
  /// Each row ends at this scale of the outline and this height above or below the girdle.
  let crown: [(scale: Float, height: Float)], pavilion: [(scale: Float, depth: Float)]

  static func cornered(width w: Float, height h: Float, corner c: Float) -> [SIMD2<Float>] {
    [[w, h - c], [w - c, h], [c - w, h], [-w, h - c], [-w, c - h], [c - w, -h], [w - c, -h], [w, c - h]]
  }

  func build() -> (facets: [Plane], girdle: [Plane]) {
    let belt: Float = 0.022
    func rows(_ steps: [(Float, Float)], sign: Float) -> [Plane] {
      var planes: [Plane] = [], from: (Float, Float) = (1, 0)
      for step in steps {
        for i in outline.indices {
          let a = outline[i], b = outline[(i + 1) % outline.count], out = simd_normalize(SIMD2(b.y - a.y, a.x - b.x))
          let face = simd_dot(out, a) < 0 ? -out : out, reach = abs(simd_dot(face, a))
          // Rows step in by the same amount on every side, so the corners stay mitred as they do on a real step cut.
          let least = outline.indices.map { j in Self.reach(outline[j], outline[(j + 1) % outline.count]) }.min() ?? reach
          let r0 = reach - (1 - from.0) * least, r1 = reach - (1 - step.0) * least
          let p = SIMD3<Float>(face * r0, sign * (belt + from.1)), q = SIMD3<Float>(face * r1, sign * (belt + step.1))
          planes.append(Plane(p, p + SIMD3(-face.y, face.x, 0), q, awayFrom: [0, 0, sign * 0.01]))
        }
        from = step
      }
      return planes
    }
    let girdle = outline.indices.map { i in
      let a = SIMD3(outline[i], 0), b = SIMD3(outline[(i + 1) % outline.count], 0)
      return Plane(a, b, a + [0, 0, 1])
    }
    let table = [Plane(normal: [0, 0, 1], offset: belt + (crown.last?.height ?? 0))]
    let top = rows(crown.map { ($0.scale, $0.height) }, sign: 1), bottom = rows(pavilion.map { ($0.scale, $0.depth) }, sign: -1)
    return (table + interleave(top, bottom), girdle)
  }

  private static func reach(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
    abs(simd_dot(simd_normalize(SIMD2(b.y - a.y, a.x - b.x)), a))
  }
}

/// Six kites meeting six long triangles, above and below. Fewer and larger faces than the round.
struct Hexagon {
  func build() -> (facets: [Plane], girdle: [Plane]) {
    let belt: Float = 0.022, crown: Float = 0.30, table: Float = 0.56, depth: Float = 0.84, step = Float.pi / 3
    func corner(_ i: Int, _ z: Float) -> SIMD3<Float> { [sin(Float(i) * step), cos(Float(i) * step), z] }
    func across(_ i: Int) -> SIMD3<Float> { [cos(Float(i) * step), -sin(Float(i) * step), 0] }
    let bezels = (0..<6).map { Plane(corner($0, belt), corner($0, belt) + across($0), corner($0, 0) * table + [0, 0, crown]) }
    let mains = (0..<6).map { Plane(corner($0, -belt), corner($0, -belt) + across($0), [0, 0, -depth]) }
    var stars: [Plane] = [], uppers: [Plane] = [], lowers: [Plane] = [], girdle: [Plane] = []
    for i in 0..<6 {
      let next = (i + 1) % 6
      let star = Brilliant.meet(bezels[i], bezels[next], height: belt + (crown - belt) * 0.46)
      let low = Brilliant.meet(mains[i], mains[next], height: -belt - depth * 0.62)
      stars.append(Plane(corner(i, 0) * table + [0, 0, crown], corner(next, 0) * table + [0, 0, crown], star))
      uppers.append(Plane(corner(i, belt), corner(next, belt), star))
      lowers.append(Plane(corner(i, -belt), corner(next, -belt), low))
      girdle.append(Plane(corner(i, 0), corner(next, 0), corner(i, 1)))
    }
    return ([Plane(normal: [0, 0, 1], offset: crown)] + interleave(bezels, mains) + stars + interleave(uppers, lowers), girdle)
  }
}

private func interleave(_ a: [Plane], _ b: [Plane]) -> [Plane] {
  var out: [Plane] = []
  for i in 0..<max(a.count, b.count) {
    if i < a.count { out.append(a[i]) }
    if i < b.count { out.append(b[i]) }
  }
  return out
}
