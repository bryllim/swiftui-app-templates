import simd

/// What a ray met first.
struct Hit {
    var distance: Float = .infinity
    /// -1 for nothing, then rings from 0, the globe and pins after them.
    var part: Int32 = -1
    var face: Face = .flat
    /// In the ring's own directions for a ring, the camera's for anything else.
    var at = V3.zero
    var normal = V3.zero

    static let globe: Int32 = 100
    static let pin: Int32 = 101
    static let pinKey: UInt8 = 210

    /// Different wherever a visible edge runs between two pixels.
    var key: UInt8 {
        switch part {
        case -1: 0
        case Self.globe: 200
        case Self.pin: Self.pinKey
        default: UInt8(part) * 8 + UInt8(face.rawValue) + 1
        }
    }
}

extension RingFrame {
    /// Meets the ring's section exactly: the flat face, both walls and the cut corners, nearest first.
    @inline(__always) func meet(_ d: V3, _ hit: inout Hit) {
        let slack: Float = 2e-4
        // Seen from its own side the face hides everything below it, so it settles the matter.
        if side != 0 {
            let t = (side * half - eye.z) / d.z
            guard t > 0 else { return }
            let x = eye.x + t * d.x, y = eye.y + t * d.y, square = x * x + y * y
            if square >= (inner + bevel) * (inner + bevel), square <= (outer - bevel) * (outer - bevel) {
                if t < hit.distance { hit = Hit(distance: t, part: Int32(number), face: .flat, at: V3(x, y, side * half)) }
                return
            }
        }
        let a = d.x * d.x + d.y * d.y, b = eye.x * d.x + eye.y * d.y
        guard a > 1e-9 else { return }
        let straight = half - bevel
        @inline(__always) func offer(_ t: Float, _ face: Face, _ low: Float, _ high: Float) {
            guard t > 0, t < hit.distance else { return }
            let z = eye.z + t * d.z
            guard z >= low - slack, z <= high + slack else { return }
            hit = Hit(distance: t, part: Int32(number), face: face, at: V3(eye.x + t * d.x, eye.y + t * d.y, z))
        }
        let outerRoot = b * b - a * (eyeFlat - outer * outer)
        guard outerRoot > 0 else { return }
        offer((-b - outerRoot.squareRoot()) / a, .outerWall, -straight, straight)
        let innerRoot = b * b - a * (eyeFlat - inner * inner)
        if innerRoot > 0 { offer((-b + innerRoot.squareRoot()) / a, .innerWall, -straight, straight) }
        let near: Float = side == 0 ? 1 : side
        for s in [near, -near] {
            // A cut corner is a slice of a cone whose radius changes as fast as its height.
            let isNear = s == near
            let (low, high) = s > 0 ? (straight, half) : (-half, -straight)
            let ca = a - d.z * d.z
            guard abs(ca) > 1e-9 else { continue }
            let k = outer + straight - s * eye.z
            let cb = b + s * d.z * k, cc = eyeFlat - k * k, root = cb * cb - ca * cc
            if root > 0 {
                let r = root.squareRoot()
                offer((-cb - r) / ca, isNear ? .outerBevel : .farOuterBevel, low, high)
            }
            let k2 = inner - straight + s * eye.z
            let cb2 = b - s * d.z * k2, cc2 = eyeFlat - k2 * k2, root2 = cb2 * cb2 - ca * cc2
            if root2 > 0 {
                let r = root2.squareRoot()
                offer((-cb2 + r) / ca, isNear ? .innerBevel : .farInnerBevel, low, high)
            }
        }
    }

    /// How much of a lamp in direction `toward` this ring hides from a point. The further the ring is from
    /// what it shades, the softer its edge.
    @inline(__always) func shade(_ point: V3, toward: V3, softness: Float) -> Float {
        guard abs(toward.z) > 1e-3 else { return 0 }
        let t = -point.z / toward.z
        guard t > 0.01 else { return 0 }
        let x = point.x + t * toward.x, y = point.y + t * toward.y
        let radius = (x * x + y * y).squareRoot()
        let blur = 0.005 + t * softness
        // A ring seen nearly edge-on from the lamp still has its thickness.
        let slant = (toward.x * toward.x + toward.y * toward.y).squareRoot() / abs(toward.z)
        let extra = min(half * slant, 0.1)
        let covered = rise(inner - extra - blur, inner - extra + blur, radius) * (1 - rise(outer + extra - blur, outer + extra + blur, radius))
        return covered * rise(0.01, 0.05, t)
    }
}

extension Rig {
    static let globeBit: UInt8 = 1 << 5
    static let pinBit: UInt8 = 1 << 6

    /// The nearest thing along the ray through a pixel. `mask` says which parts could be there at all.
    @inline(__always) func meet(_ x: Float, _ y: Float, mask: UInt8) -> Hit {
        var hit = Hit()
        for index in 0..<rings.count where mask & (1 << UInt8(index)) != 0 {
            let ring = rings.base + index
            ring.pointee.meet(ring.pointee.ray(x, y), &hit)
        }
        let d = V3(x, y, -Self.distance)
        if mask & Self.globeBit != 0, let globe {
            let a = simd_dot(d, d), b = -Self.distance * Self.distance
            let root = b * b - a * (Self.distance * Self.distance - globe.radius * globe.radius)
            if root > 0 {
                let t = (-b - root.squareRoot()) / a
                if t < hit.distance {
                    let p = V3(0, 0, Self.distance) + d * t
                    hit = Hit(distance: t, part: Hit.globe, at: p, normal: p / globe.radius)
                }
            }
        }
        if mask & Self.pinBit != 0 { for index in 0..<pins.count { meet(pin: pins[index], d, &hit) } }
        return hit
    }

    @inline(__always) private func meet(pin: PinFrame, _ d: V3, _ hit: inout Hit) {
        let eye = V3(0, 0, Self.distance)
        let along = simd_dot(d, pin.axis), start = simd_dot(eye, pin.axis)
        let flat = d - pin.axis * along, from = eye - pin.axis * start
        let a = simd_dot(flat, flat), b = simd_dot(flat, from), c = simd_dot(from, from)
        guard a > 1e-9 else { return }
        for (radius, low, high) in [(pin.radius, pin.from, pin.seat), (pin.seatRadius, pin.seat, pin.to)] {
            let root = b * b - a * (c - radius * radius)
            guard root > 0 else { continue }
            let t = (-b - root.squareRoot()) / a
            guard t > 0, t < hit.distance else { continue }
            let place = abs(start + t * along)
            guard place >= low, place <= high else { continue }
            let at = eye + d * t
            hit = Hit(distance: t, part: Hit.pin, at: at, normal: simd_normalize(at - pin.axis * simd_dot(at, pin.axis)))
        }
    }

    /// The share of the lamp that reaches a point, 0 to 1.
    @inline(__always) func lit(_ point: V3, except ring: Int32) -> Float {
        var light: Float = 1
        for index in 0..<rings.count where index != Int(ring) {
            let other = rings.base + index
            light *= 1 - other.pointee.shade(other.pointee.local(point), toward: other.pointee.lamp, softness: 0.045)
        }
        if ring != Hit.globe, let globe { light *= 1 - shade(of: globe.radius, point, toward: Studio.key, softness: 0.06) }
        return light
    }

    @inline(__always) func shade(of radius: Float, _ point: V3, toward: V3, softness: Float) -> Float {
        let along = simd_dot(point, toward)
        guard along < 0 else { return 0 }
        let away = (simd_dot(point, point) - along * along).squareRoot(), blur = 0.006 - along * softness
        return 1 - rise(radius - blur, radius + blur, away)
    }
}
