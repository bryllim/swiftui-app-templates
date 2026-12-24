import SwiftUI

/// The surface everything sits on: graphite or satin aluminium, brushed so faintly that it is felt more than seen.
struct Ground: View {
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            LinearGradient(colors: [palette.groundHigh.color, palette.ground.color, palette.groundLow.color],
                           startPoint: .top, endPoint: .bottom)
            Grain.brushed?.resizable(resizingMode: .tile).opacity(palette.isBright ? 0.022 : 0.022)
            // Breaks up the banding a long dark gradient shows on an eight-bit screen.
            Grain.fine?.resizable(resizingMode: .tile).opacity(palette.isBright ? 0.02 : 0.03)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// Two small tiles of noise, drawn once when first needed.
enum Grain {
    static let fine = tile(width: 192, height: 192) { generator, _ in generator.next() }

    /// Long horizontal streaks: each row is one value that drifts slowly along its length.
    static let brushed = tile(width: 512, height: 256) { generator, state in
        state += (generator.next() - state) * 0.05
        return 0.5 + (state - 0.5) * 2.2
    }

    struct Generator {
        private var seed: UInt64 = 0x5EED_0F57
        mutating func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
    }

    /// Grey noise, half black and half white, so laying it over a colour does not change how bright it looks.
    /// Rows run on past the edge and are blended back over their own beginning, which hides the join.
    private static func tile(width: Int, height: Int, value: (inout Generator, inout Double) -> Double) -> Image? {
        var generator = Generator(), pixels = [UInt8]()
        pixels.reserveCapacity(width * height * 2)
        let join = width / 4
        for _ in 0..<height {
            var state = 0.5
            let row = (0..<width + join).map { _ in value(&generator, &state) }
            for column in 0..<width {
                let share = min(Double(column) / Double(join), 1)
                let tone = min(max(share < 1 ? row[column] * share + row[column + width] * (1 - share) : row[column], 0), 1)
                let alpha = UInt8(abs(tone - 0.5) * 2 * 255)
                pixels.append(tone > 0.5 ? alpha : 0)
                pixels.append(alpha)
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 16, bytesPerRow: width * 2,
                                  space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return Image(decorative: image, scale: 2)
    }
}

#Preview("Ground") { Ground() }
