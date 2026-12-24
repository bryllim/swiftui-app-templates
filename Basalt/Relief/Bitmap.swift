import CoreGraphics
import Foundation

/// Pixels being worked out by hand, and the picture they become.
///
/// The layout is the one the display hardware uses, so putting the picture on screen never
/// makes Core Animation convert it on the main thread.
struct Bitmap: @unchecked Sendable {
    let width: Int
    let height: Int
    let pixels: UnsafeMutablePointer<UInt32>

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        pixels = .allocate(capacity: width * height)
        pixels.initialize(repeating: 0, count: width * height)
    }

    /// Hands the pixels over to a picture, which frees them when it goes.
    func picture() -> CGImage? {
        let bytes = width * height * MemoryLayout<UInt32>.stride
        guard let provider = CGDataProvider(dataInfo: nil, data: pixels, size: bytes, releaseData: { _, data, _ in
            UnsafeMutableRawPointer(mutating: data).deallocate()
        }) else {
            pixels.deallocate()
            return nil
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
                                                | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// A plane of numbers the size of the picture.
struct Plane: @unchecked Sendable {
    let width: Int
    let height: Int
    let values: UnsafeMutablePointer<Float>

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        values = .allocate(capacity: width * height)
        values.initialize(repeating: 0, count: width * height)
    }

    func free() { values.deallocate() }

    func row(_ y: Int) -> UnsafeMutablePointer<Float> { values + y * width }
}

/// Runs a pass over every row, a band of rows to a core.
func eachRow(of height: Int, _ body: @Sendable (Int) -> Void) {
    let band = 24
    DispatchQueue.concurrentPerform(iterations: (height + band - 1) / band) { index in
        for y in (index * band)..<min((index + 1) * band, height) { body(y) }
    }
}

@inline(__always) func clamp(_ value: Float, _ low: Float, _ high: Float) -> Float { min(max(value, low), high) }
@inline(__always) func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func smooth(_ low: Float, _ high: Float, _ value: Float) -> Float {
    let t = clamp((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)
}
