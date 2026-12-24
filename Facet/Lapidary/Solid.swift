import simd

/// The corners of a convex stone, worked out from its planes by clipping. The tracer needs only the planes; the corners
/// are for the parts of the app that ask questions about shape: tests, silhouettes and the small line drawing.
public struct Solid: Sendable {
  public struct Face: Sendable {
    /// Which plane of the list this face lies on.
    public let plane: Int
    /// Corners in order, anticlockwise when seen from outside.
    public let corners: [SIMD3<Float>]
  }

  public let planes: [Plane]
  public let faces: [Face]

  public init(planes: [Plane]) {
    self.planes = planes
    faces = planes.indices.compactMap { index in
      let corners = Solid.clip(index, by: planes)
      return corners.count > 2 ? Face(plane: index, corners: corners) : nil
    }
  }

  /// Starts with a square far larger than the stone, lying in the plane, and trims it with every other plane.
  private static func clip(_ index: Int, by planes: [Plane]) -> [SIMD3<Float>] {
    let plane = planes[index]
    let aside: SIMD3<Float> = abs(plane.normal.z) < 0.9 ? [0, 0, 1] : [1, 0, 0]
    let u = simd_normalize(simd_cross(aside, plane.normal)), v = simd_cross(plane.normal, u)
    let middle = plane.normal * plane.offset, reach: Float = 8
    var corners = [-u - v, u - v, u + v, v - u].map { middle + $0 * reach }
    for (other, cutter) in planes.enumerated() where other != index {
      if simd_dot(cutter.normal, plane.normal) > 0.999_999, cutter.offset > plane.offset { continue }
      var kept: [SIMD3<Float>] = []
      for i in corners.indices {
        let a = corners[i], b = corners[(i + 1) % corners.count]
        let da = cutter.distance(to: a), db = cutter.distance(to: b)
        if da <= 1e-5 { kept.append(a) }
        if (da < -1e-5 && db > 1e-5) || (da > 1e-5 && db < -1e-5) { kept.append(a + (b - a) * (da / (da - db))) }
      }
      corners = kept
      if corners.count < 3 { return [] }
    }
    // Corners closer together than this are one corner found twice.
    var distinct: [SIMD3<Float>] = []
    for corner in corners where !distinct.contains(where: { simd_distance($0, corner) < 1e-3 }) { distinct.append(corner) }
    return distinct
  }
}
