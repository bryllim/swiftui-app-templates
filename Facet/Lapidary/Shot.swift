import CoreGraphics
import Foundation
import simd

/// One photograph of a stone: which stone, how it is turned, and how it is lit.
public struct Shot: Sendable, Equatable {
  public enum Room: Sendable, Equatable { case black, white }

  public var stone: Stone
  public var turn: simd_quatf
  public var room: Room
  /// 1 is the full light of the room. Lower for a stone that is waiting or overdue.
  public var exposure: Float
  /// Where a carried lamp is, as a direction from the stone, and how bright.
  public var lamp: SIMD3<Float>
  public var lampPower: Float

  public init(stone: Stone, turn: simd_quatf, room: Room, exposure: Float = 1, lamp: SIMD3<Float> = [0, 0, 1], lampPower: Float = 0) {
    self.stone = stone; self.turn = turn; self.room = room; self.exposure = exposure
    self.lamp = simd_normalize(lamp); self.lampPower = lampPower
  }

  /// The stone is about two units across; a picture shows this many either side of its middle, leaving room for the
  /// corners of the longer cuts and for the glow.
  public static let reach: Float = 1.42
  /// How much of a flash spreads into the black around it.
  static let glowStrength: Float = 0.55

  /// Takes the picture, `side` pixels square, with `samples` rays to a pixel.
  public func image(side: Int, samples: Int) -> CGImage? {
    guard side > 0 else { return nil }
    let shells = self.shells(), walls = shells.map(\.walls)
    defer { withExtendedLifetime(shells) {} }
    let tracer = Tracer(murk: murk, studio: studio, exposure: exposure, passing: lamp, passingPower: lampPower,
                        edgeWidth: Self.edge(side: side, isFine: samples > 1), bounces: samples > 1 ? 9 : 5, isDraft: samples == 1)
    let film = Film(side: side)
    let camera = SIMD3<Float>(0, 0, 7.5), unit = 2 * Self.reach / Float(side)
    let spots = Self.spots(samples)
    // Rows are dealt out in bands so that every core gets some of the middle, where the work is.
    let bands = min(side, 48)
    DispatchQueue.concurrentPerform(iterations: bands) { band in
      var y = band
      while y < side {
        for x in 0..<side {
          var sum = SIMD3<Float>.zero, bright = SIMD3<Float>.zero, covered: Float = 0
          for (i, spot) in spots.enumerated() {
            let at = SIMD3((Float(x) + spot.x) * unit - Self.reach, Self.reach - (Float(y) + spot.y) * unit, 0)
            // Nothing is ever this far from the middle, so the corners of the picture cost nothing.
            if simd_length_squared(at) > 2.0 { continue }
            let spread = samples > 1 ? (Float((i * 5) % samples) + 0.5) / Float(samples) - 0.5 : 0
            guard let light = tracer.colour(walls, from: camera, towards: simd_normalize(at - camera), spread: spread) else { continue }
            sum += Film.develop(light); covered += 1
            bright += simd_max(light - 1.4, .zero)
          }
          film.put(x, y, SIMD4(sum, covered) / Float(spots.count), glow: simd_min(bright / Float(spots.count), SIMD3(repeating: 9)))
        }
        y += bands
      }
    }
    return film.print(glowing: room == .black ? Self.glowStrength : 0)
  }

  /// Half the width of a bevel: about a pixel, whatever the size of the picture.
  static func edge(side: Int, isFine: Bool) -> Float { reach * 2 / Float(side) * (isFine ? 1.1 : 0.8) }

  /// Light lost per unit of travel, for each body tone.
  var murk: Float { switch stone.body { case .clear: 0; case .smoke: 0.42; case .black: 1.25 } }

  var studio: Studio { room == .black ? .black : .white }

  func shells() -> [Tracer.Shell] {
    halves(of: stone.surfaces()).map { Tracer.Shell($0.surfaces, turned: turn, shift: $0.shift) }
  }

  /// The one closed solid of a whole stone, or the two of a split one, and how far each has been moved.
  func halves(of surfaces: [Stone.Surface]) -> [(surfaces: [Stone.Surface], shift: SIMD3<Float>)] {
    guard stone.split > 0 else { return [(surfaces, .zero)] }
    // Cleaved a little off centre, on a slope: a clean break, but not a neat half.
    let normal = simd_normalize(SIMD3<Float>(0.86, 0.34, 0.38)), offset: Float = 0.07
    return [Float(1), -1].map { side in
      let face = Stone.Surface(plane: Plane(normal: normal * side, offset: offset * side), polish: 1)
      return (surfaces + [face], turn.act(normal) * (-side * stone.split / 2))
    }
  }

  /// Evenly spread places in a pixel to look through.
  private static func spots(_ count: Int) -> [SIMD2<Float>] {
    if count == 1 { return [[0.5, 0.5]] }
    return (0..<count).map { i in
      let x = (Float(i) + 0.5) / Float(count), y = Float(i) * 0.618_034 + 0.31
      return SIMD2(x, y - floor(y))
    }
  }
}
