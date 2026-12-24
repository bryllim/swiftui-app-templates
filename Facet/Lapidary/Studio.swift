import Foundation
import simd

/// The room the stone is photographed in: softboxes, strips and a few hard lamps, worked out once into a map of light
/// by direction. The tracer looks light up here millions of times a second, so nothing is calculated on the way.
///
/// +z is towards the camera, +y is up. A stone facing the camera sends most of its light back out the way it came,
/// so what is hung near the camera matters more than what is behind the stone.
struct Studio: Sendable {
  static let side = 512
  /// Light arriving from each direction. Four numbers so a fetch is one aligned load.
  let light: [SIMD4<Float>]
  /// The same room seen through ground glass: what a rough face gathers.
  let soft: [SIMD4<Float>]
  static let softSide = 24
  /// How much of that shows on the inside of a rough wall, seen through a polished face. On a white set there is so much
  /// light about that the inside would otherwise burn out.
  let within: Float
  /// The brightest thing the outside of a face will mirror. A hard lamp seen whole in the table is a white disc and
  /// hides the stone, so the hard lamps are kept for the inside, where the facets break them up.
  let dazzle: Float

  static let black = Studio(lamps: blackRoom, matt: 0.01...0.86, within: 0.55, dazzle: 2.4, key: 0, ambient: { d in SIMD3(repeating: 0.010 + 0.018 * max(0, d.y)) })
  static let white = Studio(lamps: whiteRoom, matt: 0.12...1.12, within: 0.27, dazzle: 1.1, key: 0.7, ambient: { d in
    // A white sweep behind and above, with the sides of the set left dark: that is what draws the edge of a clear
    // stone on a white ground. Without it the stone is white on white and disappears.
    let sides = 0.24 + 0.76 * smooth(0.12, 0.62, abs(d.z + 0.08))
    return SIMD3(repeating: (0.94 + 0.16 * smooth(-0.4, 0.9, d.y) - 0.46 * smooth(0.0, 0.95, d.z)) * sides)
  })

  /// A rectangle of light hung in the room, facing the stone.
  struct Lamp {
    var direction: SIMD3<Float>
    /// Half width and half height, as tangents of the angle they cover.
    var size: SIMD2<Float>
    var power: Float
    var turn: Float = 0
    /// How gently the edge falls away.
    var edge: Float = 0.06
    /// Brightness across the box, from one side to the other, so a face that mirrors it shows a gradient.
    var fall: SIMD2<Float> = [0, 0]
    var tint: SIMD3<Float> = [1, 1, 1]
    /// How many panes it is divided into, across and up. A large flat face mirrors a whole box at once, and without
    /// the bars between panes it would be one blank sheet of white.
    var panes: SIMD2<Float> = [1, 1]
    var isRound = false
    /// Black card on a white set: takes light away instead of adding it.
    var blocks = false
  }

  private static let blackRoom: [Lamp] = {
    var lamps = [
      Lamp(direction: [-0.55, 0.75, 0.55], size: [0.55, 0.38], power: 1.9, turn: 0.5, fall: [-0.7, 0.5], tint: [0.97, 0.985, 1.03], panes: [3, 1]),
      Lamp(direction: [0.95, 0.25, 0.30], size: [0.12, 0.95], power: 2.4, turn: -0.15, fall: [0, 0.6], panes: [1, 5]),
      Lamp(direction: [-0.98, -0.05, 0.10], size: [0.07, 0.85], power: 1.6, turn: 0.1, fall: [0, -0.5]),
      Lamp(direction: [0.15, 0.95, -0.30], size: [0.75, 0.20], power: 2.0, fall: [0.6, 0], panes: [5, 1]),
      Lamp(direction: [0.30, -0.85, 0.45], size: [0.60, 0.16], power: 0.35, edge: 0.2),
      Lamp(direction: [0.45, 0.30, 0.85], size: [0.20, 0.30], power: 1.5, turn: 0.4, fall: [0.4, 0.4], panes: [1, 3]),
      Lamp(direction: [-0.42, -0.38, 0.85], size: [0.24, 0.10], power: 0.8, turn: 0.7, fall: [0.3, 0]),
      Lamp(direction: [0.35, 0.25, -0.90], size: [0.30, 0.42], power: 0.45, turn: 0.3, edge: 0.25),
    ]
    lamps += pins(24, power: 26)
    return lamps
  }()

  private static let whiteRoom: [Lamp] = {
    var lamps = [
      // The camera and whoever is behind it.
      Lamp(direction: [0.05, 0.02, 1], size: [0.46, 0.52], power: 0.97, edge: 0.10, blocks: true),
      Lamp(direction: [0.90, 0.10, 0.45], size: [0.30, 1.0], power: 0.97, turn: -0.2, edge: 0.04, blocks: true),
      Lamp(direction: [-0.88, -0.10, 0.50], size: [0.20, 0.9], power: 0.96, turn: 0.25, edge: 0.04, blocks: true),
      Lamp(direction: [-0.15, 0.80, 0.55], size: [0.75, 0.12], power: 0.94, turn: 0.1, edge: 0.03, blocks: true),
      Lamp(direction: [0.62, 0.66, 0.50], size: [0.14, 0.42], power: 0.92, turn: 0.7, edge: 0.03, blocks: true),
      Lamp(direction: [0.20, -0.85, 0.40], size: [0.80, 0.30], power: 0.92, edge: 0.10, blocks: true),
      Lamp(direction: [-0.60, -0.62, 0.52], size: [0.16, 0.34], power: 0.90, turn: -0.6, edge: 0.03, blocks: true),
      Lamp(direction: [0.55, 0.10, -0.85], size: [0.16, 0.8], power: 0.86, turn: 0.3, edge: 0.10, blocks: true),
      Lamp(direction: [-0.50, -0.35, -0.80], size: [0.12, 0.6], power: 0.80, turn: -0.4, edge: 0.10, blocks: true),
      Lamp(direction: [-0.55, 0.72, 0.42], size: [0.30, 0.20], power: 2.4, turn: 0.5, fall: [-0.5, 0.5], panes: [3, 1]),
    ]
    lamps += pins(24, power: 30)
    return lamps
  }()

  /// Small hard lamps scattered over the half of the room in front of the stone. These are what make it sparkle, and
  /// the only thing bright enough and small enough for a facet to pull apart into colours.
  private static func pins(_ count: Int, power: Float) -> [Lamp] {
    (0..<count).map { i in
      let turn = Float(i) * 2.399_963, z = 0.93 - 1.05 * (Float(i) + 0.5) / Float(count), r = (1 - z * z).squareRoot()
      let strength = 0.45 + 0.55 * abs(sin(Float(i) * 1.7))
      return Lamp(direction: [cos(turn) * r, sin(turn) * r, z], size: [0.024, 0.024], power: power * strength, edge: 0.014, isRound: true)
    }
  }

  /// - Parameter matt: how bright a matt surface is where it faces the dark, and where it faces the light.
  /// - Parameter key: how much of a matt surface's light comes from one side, up and to the left, and not from all round.
  init(lamps: [Lamp], matt: ClosedRange<Float>, within: Float, dazzle: Float, key: Float, ambient: (SIMD3<Float>) -> SIMD3<Float>) {
    self.within = within
    self.dazzle = dazzle
    let hung = lamps.map { lamp -> (Lamp, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) in
      let to = simd_normalize(lamp.direction), up: SIMD3<Float> = abs(to.y) > 0.95 ? [0, 0, 1] : [0, 1, 0]
      let right = simd_normalize(simd_cross(up, to)), above = simd_cross(to, right)
      return (lamp, to, right * cos(lamp.turn) + above * sin(lamp.turn), above * cos(lamp.turn) - right * sin(lamp.turn))
    }
    func look(_ d: SIMD3<Float>) -> SIMD3<Float> {
      var sum = ambient(d)
      for (lamp, to, right, above) in hung {
        let facing = simd_dot(d, to)
        guard facing > 0.1 else { continue }
        let x = simd_dot(d, right) / facing, y = simd_dot(d, above) / facing
        let cover = lamp.isRound ? smooth(lamp.size.x + lamp.edge, lamp.size.x - lamp.edge, (x * x + y * y).squareRoot())
          : smooth(lamp.size.x + lamp.edge, lamp.size.x - lamp.edge, abs(x)) * smooth(lamp.size.y + lamp.edge, lamp.size.y - lamp.edge, abs(y))
        guard cover > 0 else { continue }
        if lamp.blocks { sum *= 1 - cover * lamp.power; continue }
        let bars = Studio.bar(x / lamp.size.x, lamp.panes.x) * Studio.bar(y / lamp.size.y, lamp.panes.y)
        let slope = 1 + lamp.fall.x * x / max(lamp.size.x, 0.01) + lamp.fall.y * y / max(lamp.size.y, 0.01)
        sum += lamp.tint * lamp.power * cover * max(0.05, slope) * (0.16 + 0.84 * bars)
      }
      return sum
    }
    let n = Studio.side
    let map = (0..<n * n).map { SIMD4(look(Studio.direction($0 % n, $0 / n, n)), 0) }
    light = map
    // What a matt surface facing each way collects, summed from a coarse reading of the room.
    let c = 40
    let coarse = (0..<c * c).map { i in (Studio.direction(i % c, i / c, c), simd_min(look(Studio.direction(i % c, i / c, c)), SIMD3(repeating: 4))) }
    let s = Studio.softSide
    let gathered = (0..<s * s).map { i -> SIMD4<Float> in
      let facing = Studio.direction(i % s, i / s, s)
      var sum = SIMD3<Float>.zero, weight: Float = 0
      for (d, l) in coarse { let k = max(0, simd_dot(d, facing)); sum += l * k; weight += k }
      let lit = 0.5 + 0.5 * simd_dot(facing, simd_normalize(SIMD3<Float>(-0.55, 0.65, 0.5)))
      return SIMD4(sum / weight * mix(1, lit * lit, key), 0)
    }
    // Averaging half a room leaves everything nearly the same grey. Stretched back out, a matt face again says
    // clearly which way it is turned.
    let levels = gathered.map(\.y), least = levels.min() ?? 0, most = levels.max() ?? 1
    soft = gathered.map { ($0 - least) * (matt.upperBound - matt.lowerBound) / max(0.001, most - least) + matt.lowerBound }
  }

  /// 0 on the bars between panes, 1 in the middle of each, with the hot centre a lamp behind cloth has.
  private static func bar(_ x: Float, _ panes: Float) -> Float {
    guard panes > 1 else { return 1 }
    let at = (x * 0.5 + 0.5) * panes, off = abs(at - floor(at) - 0.5) * 2
    return smooth(1, 0.72, off) * (1 - 0.45 * off * off)
  }

  /// The sphere of directions unfolded into a square, folding the back half's corners outwards.
  @inline(__always) static func square(_ d: SIMD3<Float>) -> SIMD2<Float> {
    let k = 1 / (abs(d.x) + abs(d.y) + abs(d.z))
    var p = SIMD2(d.x, d.y) * k
    if d.z < 0 { p = SIMD2((1 - abs(p.y)) * (p.x < 0 ? -1 : 1), (1 - abs(p.x)) * (p.y < 0 ? -1 : 1)) }
    return p * 0.5 + 0.5
  }

  static func direction(_ x: Int, _ y: Int, _ n: Int) -> SIMD3<Float> {
    let u = (Float(x) + 0.5) / Float(n) * 2 - 1, v = (Float(y) + 0.5) / Float(n) * 2 - 1
    let z = 1 - abs(u) - abs(v)
    var p = SIMD2(u, v)
    if z < 0 { p = SIMD2((1 - abs(v)) * (u < 0 ? -1 : 1), (1 - abs(u)) * (v < 0 ? -1 : 1)) }
    return simd_normalize(SIMD3(p, z))
  }
}

@inline(__always) func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
  let t = min(max((x - a) / (b - a), 0), 1)
  return t * t * (3 - 2 * t)
}

@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
