import CoreGraphics
import Foundation

public typealias Colour = SIMD3<Float>

@inline(__always) func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { (a * b).sum() }
@inline(__always) func unit(_ a: SIMD3<Float>) -> SIMD3<Float> { a / max(dot(a, a).squareRoot(), 1e-6) }
@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func mix(_ a: Colour, _ b: Colour, _ t: Float) -> Colour { a + (b - a) * t }
@inline(__always) func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { min(max(x, low), high) }
@inline(__always) func step(_ low: Float, _ high: Float, _ x: Float) -> Float {
    let t = clamp((x - low) / (high - low))
    return t * t * (3 - 2 * t)
}
@inline(__always) func bell(_ x: Float, _ width: Float) -> Float { exp(-(x * x) / (width * width)) }
@inline(__always) func raise(_ c: Colour, _ power: Float) -> Colour {
    Colour(pow(c.x, power), pow(c.y, power), pow(c.z, power))
}

/// Linear light to the 8-bit sRGB curve, by table: `pow` for three channels of two million pixels is not free.
enum Encoding {
    static let table: [UInt8] = (0...4096).map { index in
        let x = Double(index) / 4096
        let y = x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
        return UInt8((min(max(y, 0), 1) * 255).rounded())
    }
}

/// Works a picture out in linear light, with rows shared out between the processor's cores.
///
/// It is written the way Core Animation wants it: blue first, rows a multiple of 64 bytes, on memory pages of its own.
/// Pictures in any other order are copied before they are shown, and a record then takes twice the memory it needs.
struct Plate {
    let image: CGImage?

    /// `alpha` is coverage. Colour comes back premultiplied by it.
    init(width: Int, height: Int, shade: @Sendable (_ x: Int, _ y: Int) -> (colour: Colour, alpha: Float)) {
        let row = (width * 4 + 63) / 64 * 64, size = row * height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let pages = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0), pages != MAP_FAILED else {
            image = nil
            return
        }
        Encoding.table.withUnsafeBufferPointer { curve in
            // Each row is written by exactly one thread.
            nonisolated(unsafe) let out = pages.assumingMemoryBound(to: UInt8.self)
            nonisolated(unsafe) let curve = curve
            DispatchQueue.concurrentPerform(iterations: height) { y in
                for x in 0..<width {
                    let (colour, alpha) = shade(x, y)
                    guard alpha > 0 else { continue }
                    // A little noise before rounding, so slow gradients do not band.
                    let dither = Plate.noise(x, y), at = y * row + x * 4
                    for channel in 0..<3 {
                        let encoded = Float(curve[Int(clamp(colour[channel]) * 4096)]) * alpha
                        out[at + 2 - channel] = UInt8(clamp(encoded + dither, 0, 255 * alpha))
                    }
                    out[at + 3] = UInt8(alpha * 255 + 0.5)
                }
            }
        }
        guard let provider = CGDataProvider(dataInfo: nil, data: pages, size: size, releaseData: { _, data, size in munmap(UnsafeMutableRawPointer(mutating: data), size) }) else {
            munmap(pages, size)
            image = nil
            return
        }
        image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    @inline(__always) private static func noise(_ x: Int, _ y: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Float((h ^ (h >> 16)) & 1023) / 1023
    }
}
