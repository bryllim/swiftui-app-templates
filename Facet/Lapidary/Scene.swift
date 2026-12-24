import simd

/// A shot laid out in memory the way the shader reads it. The order and types here match `struct Scene` there.
struct Scene {
  struct Shell {
    var shift = SIMD4<Float>.zero
    var range = SIMD4<Int32>.zero
    /// The stone's own upright, and the square of how far the belt is from it at its nearest.
    var axis = SIMD4<Float>.zero
    var belt = SIMD4<Int32>.zero
  }

  var look = SIMD4<Float>.zero
  var lamp = SIMD4<Float>.zero
  var still = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
  var shells = (Shell(), Shell())
  var counts = SIMD4<Int32>.zero
  var plan = SIMD4<Float>.zero

  /// The planes and their finish, one list for all shells.
  static func build(_ shot: Shot, surfaces: [Stone.Surface]) -> (scene: Scene, planes: [SIMD4<Float>], faces: [SIMD2<Float>]) {
    var scene = Scene(), planes: [SIMD4<Float>] = [], faces: [SIMD2<Float>] = []
    let back = simd_float3x3(shot.turn.inverse)
    scene.still = (SIMD4(back.columns.0, 0), SIMD4(back.columns.1, 0), SIMD4(back.columns.2, 0))
    scene.lamp = SIMD4(shot.lamp, shot.lampPower)
    scene.look = SIMD4(shot.murk, shot.exposure, shot.studio.within, 0)
    let shells = shot.halves(of: surfaces).map { surfaces, shift in
      // The belt goes last and is searched only when a ray ends up near it. It can be a third of all the planes.
      let ordered = surfaces.filter { !$0.isBelt } + surfaces.filter(\.isBelt)
      let start = planes.count, belt = surfaces.count(where: \.isBelt), skin = ordered.firstIndex(where: \.isSkin)
      for surface in ordered {
        let n = shot.turn.act(surface.plane.normal)
        planes.append(SIMD4(n, surface.plane.offset + simd_dot(n, shift)))
        faces.append(SIMD2(surface.polish, surface.isSkin ? 1 : 0))
      }
      let hides = surfaces.count(where: \.isSkin), near = surfaces.filter(\.isBelt).map(\.plane.offset).min() ?? 0
      return Shell(shift: SIMD4(shift, 0), range: SIMD4(Int32(start), Int32(ordered.count - belt), Int32(start + (skin ?? 0)), Int32(hides)),
                   axis: SIMD4(shot.turn.act([0, 0, 1]), near * near * 0.999), belt: SIMD4(Int32(start + ordered.count - belt), Int32(belt), 0, 0))
    }
    scene.shells.0 = shells[0]
    if shells.count > 1 { scene.shells.1 = shells[1] }
    scene.counts.x = Int32(shells.count)
    return (scene, planes, faces)
  }
}
