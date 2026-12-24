import Foundation
import simd

/// Follows light through a convex stone.
///
/// A ray meets the outside, splits into a mirror image of the room and a refracted ray, and the refracted ray is
/// followed as it bounces between the back faces, leaking a little of the room in at each one. That is all a cut
/// stone is: a set of flat mirrors showing you the lamps behind your own head.
struct Tracer: Sendable {
  /// Light lost per unit of travel inside the stone.
  let murk: Float
  let studio: Studio
  let exposure: Float
  /// A lamp that can be carried past the stone. Zero strength when there is none.
  let passing: SIMD3<Float>
  let passingPower: Float
  /// Half the width of a facet's edge, in stone units: about half a pixel.
  let edgeWidth: Float
  let bounces: Int
  /// While a stone is moving, all three colours share one path through it and the skin is read less finely. The eye
  /// cannot follow either at speed, and it makes a frame several times cheaper.
  let isDraft: Bool

  /// One closed solid, turned to face the camera, laid out in plain memory: planes packed eight to a vector for the
  /// search, and one by one for shading. A picture asks which wall comes next several million times, so there are no
  /// arrays to check or count references to on the way.
  final class Shell: @unchecked Sendable {
    /// What the tracer reads. Written once before any thread sees it, and freed with the shell.
    struct Walls: @unchecked Sendable {
      let packs: Int, count: Int
      let nx: UnsafeMutablePointer<SIMD8<Float>>, ny: UnsafeMutablePointer<SIMD8<Float>>, nz: UnsafeMutablePointer<SIMD8<Float>>
      let reach: UnsafeMutablePointer<SIMD8<Float>>
      let normal: UnsafeMutablePointer<SIMD4<Float>>
      /// 1 for the crystal's own skin, 0 for anything a wheel has touched.
      let skin: UnsafeMutablePointer<Float>
      /// The skin's planes again on their own, for walking down to its surface.
      let crust: UnsafeMutablePointer<SIMD8<Float>>, crustPacks: Int
      let polish: UnsafeMutablePointer<Float>
      /// Undoes the stone's turn, so its skin stays put on the stone.
      let still: simd_float3x3, shift: SIMD3<Float>
      /// True while any of the crystal's own skin is left.
      let isRaw: Bool
    }
    let walls: Walls

    init(_ surfaces: [Stone.Surface], turned: simd_quatf, shift: SIMD3<Float>) {
      let count = surfaces.count, packs = (count + 7) / 8
      let hides = surfaces.filter(\.isSkin), crustPacks = (hides.count + 7) / 8
      func room<T>(_ n: Int, _ empty: T) -> UnsafeMutablePointer<T> {
        let p = UnsafeMutablePointer<T>.allocate(capacity: n); p.initialize(repeating: empty, count: n); return p
      }
      walls = Walls(packs: packs, count: count, nx: room(packs, .zero), ny: room(packs, .zero), nz: room(packs, .zero),
                    reach: room(packs, SIMD8(repeating: 1)), normal: room(count, .zero), skin: room(count, 0), crust: room(crustPacks * 4, .zero), crustPacks: crustPacks,
                    polish: room(count, 1), still: simd_float3x3(turned.inverse), shift: shift, isRaw: surfaces.contains { $0.polish <= 0 && $0.isSkin })
      for (i, surface) in surfaces.enumerated() {
        let n = turned.act(surface.plane.normal), offset = surface.plane.offset + simd_dot(n, shift)
        walls.nx[i >> 3][i & 7] = n.x; walls.ny[i >> 3][i & 7] = n.y; walls.nz[i >> 3][i & 7] = n.z
        walls.reach[i >> 3][i & 7] = offset
        walls.normal[i] = SIMD4(n, offset)
        walls.skin[i] = surface.isSkin ? 1 : 0
        walls.polish[i] = surface.polish
      }
      for i in 0..<crustPacks * 8 {
        let hide = hides[min(i, hides.count - 1)], n = turned.act(hide.plane.normal), at = (i >> 3) * 4, lane = i & 7
        walls.crust[at][lane] = n.x; walls.crust[at + 1][lane] = n.y; walls.crust[at + 2][lane] = n.z
        walls.crust[at + 3][lane] = hide.plane.offset + simd_dot(n, shift)
      }
    }
    deinit {
      walls.nx.deallocate(); walls.ny.deallocate(); walls.nz.deallocate(); walls.reach.deallocate()
      walls.normal.deallocate(); walls.skin.deallocate(); walls.crust.deallocate(); walls.polish.deallocate()
    }
  }

  // MARK: Finding faces

  /// Where a ray inside the stone reaches the far wall.
  @inline(__always) func leave(_ s: Shell.Walls, _ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (t: Float, face: Int) {
    var best = SIMD8<Float>(repeating: 1e9), which = SIMD8<Int32>(repeating: 0)
    var index = SIMD8<Int32>(0, 1, 2, 3, 4, 5, 6, 7)
    let none = SIMD8<Float>(repeating: 1e9), least = SIMD8<Float>(repeating: 1e-5)
    let dx = SIMD8<Float>(repeating: d.x), dy = SIMD8<Float>(repeating: d.y), dz = SIMD8<Float>(repeating: d.z)
    let ox = SIMD8<Float>(repeating: -o.x), oy = SIMD8<Float>(repeating: -o.y), oz = SIMD8<Float>(repeating: -o.z)
    for i in 0..<s.packs {
      let nx = s.nx[i], ny = s.ny[i], nz = s.nz[i]
      let into = simd_muladd(nz, dz, simd_muladd(ny, dy, nx * dx))
      let gap = simd_muladd(nz, oz, simd_muladd(ny, oy, simd_muladd(nx, ox, s.reach[i])))
      // Walls behind the ray are given a distance nothing can match.
      let t = (gap / into).replacing(with: none, where: into .<= least)
      let nearer = t .< best
      best.replace(with: t, where: nearer)
      which.replace(with: index, where: nearer)
      index = index &+ 8
    }
    var t = best[0], face = which[0]
    for i in 1..<8 where best[i] < t { t = best[i]; face = which[i] }
    return (max(t, 0), Int(face))
  }

  /// Where a ray from the camera meets the outside, or nothing if it misses.
  @inline(__always) func enter(_ s: Shell.Walls, _ o: SIMD3<Float>, _ d: SIMD3<Float>) -> (t: Float, face: Int)? {
    var far = SIMD8<Float>(repeating: 1e9), near = SIMD8<Float>(repeating: -1e9)
    var which = SIMD8<Int32>(repeating: -1), index = SIMD8<Int32>(0, 1, 2, 3, 4, 5, 6, 7)
    for i in 0..<s.packs {
      let nx = s.nx[i], ny = s.ny[i], nz = s.nz[i]
      let into = nx * d.x + ny * d.y + nz * d.z
      let t = (s.reach[i] - (nx * o.x + ny * o.y + nz * o.z)) / into
      // Facing the ray, a wall is a way in; facing along it, a way out. The spare lanes of the last pack have no
      // direction at all and count as neither.
      let isEntry = into .< -1e-7
      let later = isEntry .& (t .> near)
      near.replace(with: t, where: later)
      which.replace(with: index, where: later)
      far = simd_min(far, t.replacing(with: 1e9, where: into .<= 1e-7))
      index = index &+ 8
    }
    let first = simd_reduce_max(near)
    guard first < simd_reduce_min(far), first > 0 else { return nil }
    var face = -1
    for i in 0..<8 where near[i] == first { face = Int(which[i]) }
    return face >= 0 ? (first, face) : nil
  }

  // MARK: Light

  /// The room in one direction, seen from a point on the stone. Letting the point shift the view a little is what
  /// puts a gradient across a face instead of one flat tone.
  @inline(__always) func room(_ p: SIMD3<Float>, _ d: SIMD3<Float>) -> SIMD3<Float> {
    // The map is indexed by direction alone, so the length does not matter until the carried lamp needs it.
    let from = d + p * Tracer.nearness
    let at = Studio.square(from) * Float(Studio.side) - 0.5
    let x = max(0, min(Float(Studio.side) - 1.001, at.x)), y = max(0, min(Float(Studio.side) - 1.001, at.y))
    let ix = Int(x), iy = Int(y), fx = x - Float(ix), fy = y - Float(iy)
    var sum = studio.light.withUnsafeBufferPointer { map -> SIMD4<Float> in
      let i = iy * Studio.side + ix, j = min(ix + 1, Studio.side - 1) - ix, k = iy + 1 < Studio.side ? Studio.side : 0
      let top = map[i] + (map[i + j] - map[i]) * fx, low = map[i + k] + (map[i + k + j] - map[i + k]) * fx
      return top + (low - top) * fy
    }
    if passingPower > 0 {
      let off = 1 - simd_dot(from, passing) / simd_length(from)
      sum += passingPower * exp(-off * 90)
    }
    return SIMD3(sum.x, sum.y, sum.z)
  }

  /// What a rough surface facing this way collects.
  @inline(__always) func haze(_ n: SIMD3<Float>) -> SIMD3<Float> {
    let side = Studio.softSide, at = simd_clamp(Studio.square(n) * Float(side) - 0.5, .zero, SIMD2(repeating: Float(side) - 1.001))
    let x = Int(at.x), y = Int(at.y), fx = at.x - Float(x), fy = at.y - Float(y)
    var sum = studio.soft.withUnsafeBufferPointer { map -> SIMD4<Float> in
      let i = y * side + x, top = map[i] + (map[i + 1] - map[i]) * fx, low = map[i + side] + (map[i + side + 1] - map[i + side]) * fx
      return top + (low - top) * fy
    }
    if passingPower > 0 { sum += min(passingPower, 3) * 0.10 * max(0, simd_dot(n, passing)) }
    return SIMD3(sum.x, sum.y, sum.z)
  }

  /// How much of the light is mirrored where it passes from an index of `a` to one of `b`.
  @inline(__always) func mirror(_ cosIn: Float, _ cosOut: Float, _ a: Float, _ b: Float) -> Float {
    let s = (a * cosIn - b * cosOut) / (a * cosIn + b * cosOut), p = (a * cosOut - b * cosIn) / (a * cosOut + b * cosIn)
    return (s * s + p * p) * 0.5
  }

  /// Everything one colour of light brings back from inside.
  @inline(__always) func inside(_ s: Shell.Walls, from start: SIMD3<Float>, towards way: SIMD3<Float>, index: Float, colour: Int) -> Float {
    var p = start, d = way, weight: Float = 1, sum: Float = 0
    for _ in 0..<bounces {
      let (t, face) = leave(s, p, d)
      p += d * t
      if murk > 0 { weight *= exp(-murk * t) }
      let n = s.normal[face].xyz, polish = s.polish[face], cosIn = simd_dot(d, n)
      if polish < 1 {
        // A frosted wall glows with whatever falls on its far side, and scatters most of what hits it.
        let cloud = s.skin[face] > 0 ? Skin.shared.at(s.still * (p - s.shift)) : 0.4
        let glow = haze(n)[colour]
        sum += weight * (1 - polish) * studio.within * glow * mix(glow, 1, Tracer.evenness) * (0.10 + cloud * cloud * 1.35)
        weight *= mix(Tracer.frosted, 1, polish)
      }
      let sine = index * index * (1 - cosIn * cosIn)
      if sine < 1 {
        let cosOut = (1 - sine).squareRoot(), kept = mirror(cosIn, cosOut, index, 1)
        let out = d * index + n * (cosOut - index * cosIn)
        sum += weight * (1 - kept) * polish * room(p, out)[colour]
        weight *= mix(1, kept, polish)
      }
      if weight < 0.015 { break }
      d -= n * (2 * cosIn)
    }
    return sum + weight * 0.10 * haze(d)[colour]
  }

  /// Follows one colour of a lamp's light through the stone and reports where each part of it leaves.
  func scatter(_ s: Shell.Walls, from start: SIMD3<Float>, towards way: SIMD3<Float>, index: Float, leaving: (SIMD3<Float>, SIMD3<Float>, Float) -> Void) {
    var p = start, d = way, weight: Float = 1
    for _ in 0..<bounces {
      let (t, face) = leave(s, p, d)
      p += d * t
      if murk > 0 { weight *= exp(-murk * t) }
      let n = s.normal[face].xyz, cosIn = simd_dot(d, n), sine = index * index * (1 - cosIn * cosIn)
      guard s.polish[face] > 0.5 else { return }
      if sine < 1 {
        let cosOut = (1 - sine).squareRoot(), kept = mirror(cosIn, cosOut, index, 1)
        leaving(p, d * index + n * (cosOut - index * cosIn), weight * (1 - kept))
        weight *= kept
      }
      if weight < 0.04 { return }
      d -= n * (2 * cosIn)
    }
  }

  /// The draft version: green finds the walls, and red and blue are carried along beside it. They leave in their own
  /// directions, so the colours still part where a lamp's edge falls; only the finest slivers wait for the still.
  @inline(__always) func together(_ s: Shell.Walls, from start: SIMD3<Float>, towards ways: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>), index: SIMD3<Float>) -> SIMD3<Float> {
    var p = start, (r, g, b) = ways, weight = SIMD3<Float>(repeating: 1), sum = SIMD3<Float>.zero
    for _ in 0..<bounces {
      let (t, face) = leave(s, p, g)
      p += g * t
      if murk > 0 { weight *= exp(-murk * t) }
      let n = s.normal[face].xyz, polish = s.polish[face]
      let cosIn = SIMD3(simd_dot(r, n), simd_dot(g, n), simd_dot(b, n))
      if polish < 1 {
        let cloud = s.skin[face] > 0 ? Skin.shared.at(s.still * (p - s.shift)) : 0.4, glow = haze(n)
        sum += weight * ((1 - polish) * studio.within * (0.10 + cloud * cloud * 1.35)) * glow * (glow * (1 - Tracer.evenness) + Tracer.evenness)
        weight *= mix(Tracer.frosted, 1, polish)
      }
      let sine = index * index * (1 - cosIn * cosIn)
      if polish > 0, simd_reduce_min(sine) < 1 {
        let cosOut = simd_max(1 - sine, SIMD3(repeating: 0)).squareRoot(), lean = cosOut - index * cosIn
        let along = index * cosIn, a = (along - cosOut) / (along + cosOut), c = (index * cosOut - cosIn) / (index * cosOut + cosIn)
        let kept = simd_min((a * a + c * c) * 0.5, SIMD3(repeating: 1))
        let seen = SIMD3(room(p, r * index.x + n * lean.x).x, room(p, g * index.y + n * lean.y).y, room(p, b * index.z + n * lean.z).z)
        let out = kept.replacing(with: 1, where: sine .>= 1)
        sum += weight * (1 - out) * polish * seen
        weight *= mix3(1, out, polish)
      }
      if simd_reduce_max(weight) < 0.03 { break }
      r -= n * (2 * cosIn.x); g -= n * (2 * cosIn.y); b -= n * (2 * cosIn.z)
    }
    return sum + weight * 0.10 * haze(g)
  }

  /// Colour seen along one ray from the camera, or nothing where it misses. `spread` is where in its band each
  /// colour is sampled, from -0.5 to 0.5; varying it between samples turns three stripes into a spectrum.
  func colour(_ shells: [Shell.Walls], from o: SIMD3<Float>, towards d: SIMD3<Float>, spread: Float) -> SIMD3<Float>? {
    var best: (t: Float, face: Int, lean: SIMD3<Float>)?, which = 0
    for i in shells.indices {
      guard let outside = enter(shells[i], o, d), outside.t < best?.t ?? .infinity else { continue }
      let found = shells[i].isRaw ? settle(shells[i], o, d, from: outside) : (outside.t, outside.face, SIMD3.zero)
      if let found, found.0 < best?.t ?? .infinity { best = found; which = i }
    }
    guard let best else { return nil }
    let s = shells[which], p = o + d * best.t
    let polish = s.polish[best.face]
    var out = SIMD3<Float>.zero
    if polish > 0 { out = polished(s, at: p, face: best.face, seen: d, spread: spread) * polish }
    if polish < 1 { out += rough(s, at: p, face: best.face, leaning: best.lean, seen: d) * (1 - polish) }
    // A camera never records a single pure colour, however narrow the slice of spectrum it is shown.
    let grey = simd_dot(out, SIMD3(0.30, 0.52, 0.18))
    return (out + (grey - out) * Tracer.greying) * exposure
  }

  /// Walks on from the flat outline of the crystal to where its broken skin really begins. Returns nothing when the
  /// ray passes through a chip and out the other side, which is what gives the outline its bite.
  private func settle(_ s: Shell.Walls, _ o: SIMD3<Float>, _ d: SIMD3<Float>, from hit: (t: Float, face: Int)) -> (Float, Int, SIMD3<Float>)? {
    Skin.shared.lost.withUnsafeBufferPointer { store in
      guard let block = store.baseAddress else { return nil }
      func height(_ p: SIMD3<Float>) -> Float {
        var away = SIMD8<Float>(repeating: -1e9)
        for i in 0..<s.crustPacks {
          let at = s.crust + i * 4
          away = simd_max(away, at[0] * p.x + at[1] * p.y + at[2] * p.z - at[3])
        }
        return simd_reduce_max(away) + Tracer.relief * Skin.missing(s.still * (p - s.shift), block)
      }
      let start = height(o + d * hit.t)
      if start <= 0 { return (hit.t, hit.face, .zero) }
      let end = leave(s, o + d * (hit.t + 1e-4), d).t + hit.t
      var t = hit.t, gap = start
      for _ in 0..<(isDraft ? 12 : 22) {
        t += max(gap * 0.75, isDraft ? 0.008 : 0.003)
        if t >= end { return nil }
        gap = height(o + d * t)
        if gap < 0.0008 { break }
      }
      let p = o + d * t, face = skinward(s, p), e = Skin.span / Float(Skin.side)
      // Read a whole step of the block either side, or the steps themselves show up in the reflections.
      let slope = SIMD3(height(p + [e, 0, 0]) - height(p - [e, 0, 0]), height(p + [0, e, 0]) - height(p - [0, e, 0]), height(p + [0, 0, e]) - height(p - [0, 0, e]))
      if isDraft { return (t, face, simd_normalize(slope)) }
      let q = s.still * (p - s.shift) * 5.3, f = e * 1.5
      let fine = SIMD3(Skin.missing(q + [f, 0, 0], block) - Skin.missing(q - [f, 0, 0], block), Skin.missing(q + [0, f, 0], block) - Skin.missing(q - [0, f, 0], block),
                       Skin.missing(q + [0, 0, f], block) - Skin.missing(q - [0, 0, f], block))
      return (t, face, simd_normalize(simd_normalize(slope) + s.still.transpose * fine * 0.9))
    }
  }

  /// Which of the crystal's own flat faces a point is nearest to.
  @inline(__always) private func skinward(_ s: Shell.Walls, _ p: SIMD3<Float>) -> Int {
    var best: Float = -1e9, which = 0
    for i in 0..<s.count where s.skin[i] > 0 {
      let wall = s.normal[i], away = simd_dot(wall.xyz, p) - wall.w
      if away > best { best = away; which = i }
    }
    return which
  }

  private func polished(_ s: Shell.Walls, at p: SIMD3<Float>, face: Int, seen d: SIMD3<Float>, spread: Float) -> SIMD3<Float> {
    let n = s.normal[face].xyz, cosIn = -simd_dot(d, n)
    let glare = studio.dazzle * (1 - exp3(-room(p, d + n * (2 * cosIn)) / studio.dazzle))
    var through = SIMD3<Float>.zero, kept: Float = 0
    if isDraft {
      var bent = (SIMD3<Float>.zero, SIMD3<Float>.zero, SIMD3<Float>.zero)
      let around = (1 - cosIn * cosIn)
      let index = SIMD3(Float(-0.5), 0, 0.5) * Tracer.dispersion + Tracer.index
      let cosT = (1 - around / (index * index)).squareRoot()
      bent.0 = d / index.x + n * (cosIn / index.x - cosT.x)
      bent.1 = d / index.y + n * (cosIn / index.y - cosT.y)
      bent.2 = d / index.z + n * (cosIn / index.z - cosT.z)
      kept = mirror(cosIn, cosT.y, 1, index.y)
      through = together(s, from: p, towards: bent, index: index) * (1 - kept)
    } else { for c in 0..<3 {
      let index = Tracer.index + Tracer.dispersion * (Float(c - 1) + spread) * 0.5
      let cosT = (1 - (1 - cosIn * cosIn) / (index * index)).squareRoot()
      let bent = d / index + n * (cosIn / index - cosT)
      kept = mirror(cosIn, cosT, 1, index)
      through[c] = inside(s, from: p, towards: bent, index: index, colour: c) * (1 - kept)
    } }
    var out = through + glare * kept
    // Every real edge is a hair's breadth of bevel, and it catches a lamp that neither of its faces does.
    let (gap, other) = edge(s, p, face), bevel = max(0, 1 - gap / edgeWidth)
    if bevel > 0 {
      let across = simd_normalize(n + s.normal[other].xyz)
      let caught = room(p, simd_reflect(d, across)) * 0.30 + haze(across) * 0.22
      out += (caught - out * 0.35) * bevel * 0.75
    }
    return out
  }

  /// Uncut stone: broken glass with a frost on it. Some light glances off the breaks, some goes in and comes back out
  /// clouded, and the frost evens out what is left.
  private func rough(_ s: Shell.Walls, at p: SIMD3<Float>, face: Int, leaning lean: SIMD3<Float>, seen d: SIMD3<Float>) -> SIMD3<Float> {
    var n = lean == .zero ? s.normal[face].xyz : lean
    if simd_dot(n, d) > -0.05 { n = simd_normalize(n - d * (simd_dot(n, d) + 0.05)) }
    let cosIn = -simd_dot(d, n), cosT = (1 - (1 - cosIn * cosIn) / (Tracer.index * Tracer.index)).squareRoot()
    let kept = mirror(cosIn, cosT, 1, Tracer.index)
    let back = simd_reflect(d, n), gathered = haze(n)
    // Only the hard lamps make it through the frost as points; everything softer is smeared out.
    let glint = simd_clamp(room(p, back) - 2.9, .zero, SIMD3(repeating: 6)) * 0.55 + haze(back) * 0.9
    let bent = d / Tracer.index + n * (cosIn / Tracer.index - cosT)
    let depth = inside(s, from: p, towards: bent, index: Tracer.index, colour: 1)
    let body = murk > 0 ? exp(-murk * 1.2) : 1
    // Crests are bruised white, hollows are clear and dark.
    let hollow = Skin.shared.at(s.still * (p - s.shift)), frost = mix(0.66, 0.16, smooth(0.10, 0.75, hollow))
    return glint * kept * 1.35 + gathered * gathered * frost * (0.3 + 0.7 * body) + min(depth, 1.2) * 0.26
  }

  /// Distance across the face to its nearest edge, and the face on the other side of it.
  @inline(__always) private func edge(_ s: Shell.Walls, _ p: SIMD3<Float>, _ face: Int) -> (Float, Int) {
    let n = s.normal[face].xyz
    var best: Float = 1e9, which = face
    for i in 0..<s.packs {
      let gaps = s.reach[i] - (s.nx[i] * p.x + s.ny[i] * p.y + s.nz[i] * p.z)
      guard simd_reduce_min(gaps) < edgeWidth else { continue }
      for lane in 0..<8 where gaps[lane] < edgeWidth {
        let k = i * 8 + lane
        guard k != face, k < s.count else { continue }
        let c = simd_dot(n, s.normal[k].xyz), across = gaps[lane] / max(0.02, (1 - c * c).squareRoot())
        if across < best { best = across; which = k }
      }
    }
    return (best, which)
  }

  /// Diamond, and rather more fire than diamond has: at this size on a phone the true amount cannot be seen.
  static let index: Float = 2.417
  static let dispersion: Float = 0.044
  /// How much a point's own place on the stone shifts its view of the room, as if the lamps hung close by. It is what
  /// lays a gradient across a flat face, and what keeps a flash of colour a sliver instead of a painted face.
  static let nearness: Float = 0.30
  /// How much of a ray a rough wall still mirrors instead of scattering.
  static let frosted: Float = 0.78
  /// How even the light behind a rough wall is, from 0 for hard contrast to 1 for none.
  static let evenness: Float = 0.10
  /// How far colours are pulled towards grey, as film and paper do.
  static let greying: Float = 0.22
  /// Depth of the deepest chips in the crystal's skin, in stone units.
  static let relief: Float = 0.11
}

extension SIMD4 where Scalar == Float {
  @inline(__always) var xyz: SIMD3<Float> { SIMD3(x, y, z) }
}

@inline(__always) private func exp3(_ x: SIMD3<Float>) -> SIMD3<Float> { SIMD3(exp(x.x), exp(x.y), exp(x.z)) }
@inline(__always) private func mix3(_ a: Float, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { (b - a) * t + a }
