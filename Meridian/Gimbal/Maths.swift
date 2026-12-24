import simd

typealias V2 = SIMD2<Float>
typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>

@inline(__always) func clamp01(_ x: Float) -> Float { min(max(x, 0), 1) }

/// Zero below `a`, one above `b`, and a smooth step between them.
@inline(__always) func rise(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = clamp01((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}

@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func mix(_ a: V3, _ b: V3, _ t: Float) -> V3 { a + (b - a) * t }

/// The angle of a point as a share of a full turn, 0 up to 1. Good to a tenth of a pixel on the largest
/// ring, at a quarter of the cost of `atan2`.
@inline(__always) func turnShare(_ y: Float, _ x: Float) -> Float {
    let ax = abs(x), ay = abs(y)
    let low = min(ax, ay), high = max(ax, ay)
    guard high > 0 else { return 0 }
    let a = low / high, s = a * a
    var r = ((((0.0208351 * s - 0.085133) * s + 0.180141) * s - 0.3302995) * s + 0.999866) * a
    if ay > ax { r = .pi / 2 - r }
    if x < 0 { r = .pi - r }
    if y < 0 { r = 2 * .pi - r }
    let share = r * (1 / (2 * .pi))
    return share >= 1 ? 0 : share
}

/// How much of a pixel `size` wide, `s` from the middle of a line `width` wide, the line covers.
@inline(__always) func lineCover(_ s: Float, width: Float, size: Float) -> Float {
    let low = max(s - size / 2, -width / 2), high = min(s + size / 2, width / 2)
    return clamp01((high - low) / size)
}

/// A pointer that may cross to other threads. Every use hands each thread its own rows.
struct Shared<Element>: @unchecked Sendable {
    let base: UnsafeMutablePointer<Element>
    init(_ base: UnsafeMutablePointer<Element>) { self.base = base }
    subscript(index: Int) -> Element {
        @inline(__always) get { base[index] }
        @inline(__always) nonmutating set { base[index] = newValue }
    }
}

/// Values for one frame, in memory that every thread may read and that does not move.
final class Bench<Element>: @unchecked Sendable {
    let base: UnsafeMutablePointer<Element>
    let count: Int

    init(_ values: [Element]) {
        count = values.count
        base = .allocate(capacity: max(count, 1))
        values.withUnsafeBufferPointer { if let first = $0.baseAddress { base.initialize(from: first, count: values.count) } }
    }

    deinit {
        base.deinitialize(count: count)
        base.deallocate()
    }

    subscript(index: Int) -> Element {
        @inline(__always) get { base[index] }
    }
}
