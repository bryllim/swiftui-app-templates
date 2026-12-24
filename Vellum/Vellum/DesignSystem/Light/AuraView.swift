import SwiftUI

/// The light behind everything. It takes its colour from the mood of whatever is in front of it and never
/// quite holds still.
struct AuraView: View {
    var blend: MoodBlend
    /// Below 1 the light sinks back into the ground, for screens that are waiting or have failed.
    var presence = 1.0

    /// A finger is choosing the colour, so the light keeps up with it. Otherwise it takes its time.
    var isHeld = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isAtRest) private var isAtRest
    @Shades private var shades

    var body: some View {
        LayerHost<AuraScene>(isMoving: !isAtRest) { scene in
            scene.show(AuraField(blend: blend, isDark: scheme == .dark), presence: presence, fading: isHeld ? nil : reduceMotion ? 0.2 : 1.1)
        }
        .background(shades.ground)
        .overlay { Noise() }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Noise too faint to see, over gradients too smooth for eight bits. Without it a dark aura shows its steps.
struct Noise: View {
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let tile = Self.tile {
            Image(decorative: tile, scale: displayScale)
                .resizable(resizingMode: .tile)
                .opacity(scheme == .dark ? 0.024 : 0.020)
                .allowsHitTesting(false)
        }
    }

    private static let tile: CGImage? = {
        let side = 256
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        let bytes = (0..<side * side).map { _ -> UInt8 in
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return UInt8(truncatingIfNeeded: state >> 24)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }()
}
