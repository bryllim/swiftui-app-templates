import CoreGraphics
import SwiftUI

/// Fine noise laid faintly over a large gradient, to break up the bands an 8-bit screen would show.
struct Grain: View {
    var strength = 0.03
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let tile = GrainTile.image {
            Image(decorative: tile, scale: 2)
                .resizable(resizingMode: .tile)
                .blendMode(scheme == .dark ? .plusLighter : .multiply)
                .opacity(scheme == .dark ? strength : strength * 0.7)
                .allowsHitTesting(false)
        }
    }
}

/// One tile, made once. Outside the view so it can be made away from the main thread.
enum GrainTile {
    static let image: CGImage? = {
        let side = 192
        // A fixed seed, so the grain never shimmers from one launch or screenshot to the next.
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        let pixels = (0..<side * side).map { _ -> UInt8 in
            seed ^= seed << 13
            seed ^= seed >> 7
            seed ^= seed << 17
            return UInt8(truncatingIfNeeded: seed >> 24)
        }
        return PixelImage.grey(pixels, side: side)
    }()
}

/// Turns bytes into images, for the few pictures the app works out pixel by pixel.
enum PixelImage {
    static func grey(_ pixels: [UInt8], side: Int) -> CGImage? {
        make(pixels, width: side, height: side, channels: 1, space: CGColorSpaceCreateDeviceGray(), alpha: .none)
    }

    /// Four bytes a pixel, colour already multiplied by alpha.
    static func colour(_ pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return make(pixels, width: width, height: height, channels: 4, space: space, alpha: .premultipliedLast)
    }

    private static func make(
        _ pixels: [UInt8], width: Int, height: Int, channels: Int, space: CGColorSpace, alpha: CGImageAlphaInfo
    ) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8 * channels, bytesPerRow: width * channels,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}
