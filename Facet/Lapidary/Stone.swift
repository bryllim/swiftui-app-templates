import Foundation
import simd

/// One deck's stone at one moment: which shape it is being cut to, how much of it has been cut, and what of.
public struct Stone: Sendable, Equatable {
  public enum Body: String, Sendable, CaseIterable, Codable { case clear, smoke, black }

  public var cut: Cut
  public var body: Body
  /// How many faces are finished, counted in the order they are earned. A fraction is a face on its way in.
  public var earned: Float
  /// Chooses the shape of the rough, so no two decks start from the same crystal.
  public var seed: UInt64
  /// How far apart the two halves are, when the stone has been split.
  public var split: Float

  public init(cut: Cut, body: Body = .clear, earned: Float, seed: UInt64 = 1, split: Float = 0) {
    self.cut = cut; self.body = body; self.earned = earned; self.seed = seed; self.split = split
  }

  /// The stone with this share of its faces cut, from 0 to 1.
  public init(cut: Cut, body: Body = .clear, progress: Double, seed: UInt64 = 1, split: Float = 0) {
    self.init(cut: cut, body: body, earned: Float(progress) * Float(cut.facets.count), seed: seed, split: split)
  }

  /// A plane and how polished it is: 0 is raw, 1 is a mirror.
  struct Surface: Sendable {
    var plane: Plane
    var polish: Float
    /// Part of the crystal as it was found, rather than something cut into it.
    var isSkin = false
    /// Part of the narrow band round the widest line.
    var isBelt = false
  }

  /// The rough crystal with every earned face cut into it.
  ///
  /// Nothing is hidden or swapped: a face that is on its way moves in from outside the crystal and takes the rough
  /// away as it goes, which is what happens on a cutter's wheel.
  func surfaces() -> [Surface] {
    let facets = cut.facets, rough = Rough.crystal(around: cut, seed: seed)
    var out: [Surface] = []
    let done = min(max(earned, 0), Float(facets.count)), share = done / Float(facets.count)
    for (i, facet) in facets.enumerated() {
      let here = min(max(done - Float(i), 0), 1)
      guard here > 0 else { break }
      // The first half of a face's turn grinds it down to its plane, the second half polishes it.
      let depth = smooth(0, 0.62, here), start = rough.map { Rough.reach($0, facet) }.min() ?? 0
      var plane = facet
      plane.offset += (1 - depth) * start
      out.append(Surface(plane: plane, polish: smooth(0.5, 1, here)))
    }
    if share < 1 { out += rough.map { Surface(plane: $0, polish: 0, isSkin: true) } }
    if share > 0.3 {
      let inwards = smooth(0.3, 0.7, share), polish = smooth(0.96, 1, share)
      out += cut.girdle.map { Surface(plane: Plane(normal: $0.normal, offset: $0.offset + (1 - inwards) * 0.3), polish: polish, isBelt: true) }
    }
    return out
  }
}

/// The crystal a stone is cut from.
enum Rough {
  /// Irregular flat faces that close round the finished stone, touching it nowhere.
  static func crystal(around cut: Cut, seed: UInt64) -> [Plane] {
    let corners = cut.corners
    var random = SplitMix(state: seed &* 0x9E37_79B9 &+ 77)
    let count = 19
    return (0..<count).map { i in
      let turn = Float(i) * 2.399_963 + random.next() * 0.9, z = 1 - 2 * (Float(i) + 0.5) / Float(count) + (random.next() - 0.5) * 0.12
      let r = max(0, 1 - z * z).squareRoot()
      let normal = simd_normalize(SIMD3(cos(turn) * r, sin(turn) * r, z * 0.9))
      let reach = corners.map { simd_dot($0, normal) }.max() ?? 1
      return Plane(normal: normal, offset: reach * (1.0 + 0.10 * random.next()) + 0.015)
    }
  }

  /// How far a face has to be held back before it clears the crystal. A bound is enough: it only sets where the
  /// face starts its journey.
  static func reach(_ rough: Plane, _ facet: Plane) -> Float {
    let facing = simd_dot(rough.normal, facet.normal)
    return facing > 0.55 ? max(0.02, (rough.offset / facing - facet.offset) * 0.8) : 0.45
  }
}

struct SplitMix {
  var state: UInt64
  mutating func next() -> Float {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return Float((z ^ (z >> 31)) >> 40) / Float(1 << 24)
  }
}
