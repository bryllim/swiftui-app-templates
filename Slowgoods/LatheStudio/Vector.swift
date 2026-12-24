import simd

public typealias V2 = SIMD2<Float>
public typealias V3 = SIMD3<Float>

@inline(__always) func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }
@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func mix(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * t }

@inline(__always) func smooth(_ low: Float, _ high: Float, _ x: Float) -> Float {
    let t = clamp01((x - low) / (high - low))
    return t * t * (3 - 2 * t)
}

@inline(__always) func unit(_ v: V3) -> V3 {
    let length = simd_length_squared(v)
    return length > 1e-12 ? v * (1 / length.squareRoot()) : V3(0, 1, 0)
}

/// A turn about the vertical axis, kept as a sine and cosine because it is applied to every vertex.
struct Turn {
    let s: Float
    let c: Float

    init(_ angle: Float) {
        s = Float(sin(Double(angle)))
        c = Float(cos(Double(angle)))
    }

    @inline(__always) func apply(_ v: V3) -> V3 { V3(v.x * c + v.z * s, v.y, v.z * c - v.x * s) }
    @inline(__always) func undo(_ v: V3) -> V3 { V3(v.x * c - v.z * s, v.y, v.z * c + v.x * s) }
}

/// Lets several threads write to separate parts of one buffer. Callers keep the parts separate.
struct Shared<Element>: @unchecked Sendable {
    let base: UnsafeMutablePointer<Element>
    init(_ base: UnsafeMutablePointer<Element>) { self.base = base }
    @inline(__always) subscript(_ index: Int) -> Element {
        get { base[index] }
        nonmutating set { base[index] = newValue }
    }
}
