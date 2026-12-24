import simd

/// A flat face, held as a half space: points `p` inside the stone satisfy `normal · p <= offset`.
///
/// Every stone in the app is a list of these and nothing else. Being cut from half spaces is what guarantees that
/// each face is planar, that the solid is closed, and that the normals point outwards.
public struct Plane: Sendable, Equatable {
  public var normal: SIMD3<Float>
  public var offset: Float

  public init(normal: SIMD3<Float>, offset: Float) {
    let length = simd_length(normal)
    self.normal = normal / length
    self.offset = offset / length
  }

  /// The plane through three points, turned to face away from `inside`.
  public init(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, awayFrom inside: SIMD3<Float> = .zero) {
    var n = simd_normalize(simd_cross(b - a, c - a))
    if simd_dot(n, a - inside) < 0 { n = -n }
    self.init(normal: n, offset: simd_dot(n, a))
  }

  public func distance(to point: SIMD3<Float>) -> Float { simd_dot(normal, point) - offset }
}
