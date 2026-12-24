import SwiftUI

/// Very faint noise laid over large gradients. Eight bits per channel is not enough
/// for a slow fade to black; without this it breaks into visible bands.
struct Grain: View {
    var strength = 0.022

    @Environment(\.displayScale) private var scale

    var body: some View {
        if let tile = Self.tile {
            Image(decorative: tile, scale: scale)
                .resizable(resizingMode: .tile)
                .opacity(strength)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Made once. Half the pixels lighten and half darken, so the average stays put.
    private static let tile: CGImage? = {
        let side = 192
        var random = Xorshift(seed: 0x9E37_79B9_7F4A_7C15)
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for index in 0..<(side * side) {
            let alpha = UInt8(random.next() * 255)
            let isLight = random.next() > 0.5
            for channel in 0..<3 { pixels[index * 4 + channel] = isLight ? alpha : 0 }
            pixels[index * 4 + 3] = alpha
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()
}

/// A repeatable random sequence, so generated texture is the same on every draw.
struct Xorshift {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    /// 0 up to 1.
    mutating func next() -> Double {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Double(state >> 11) / Double(1 << 53)
    }
}
