import CoreGraphics
import simd

/// A place's sky as one low, wide picture: its own horizon with its own cloud, as they are now.
public struct SkyStrip: @unchecked Sendable {
    public let image: CGImage
    public let shade: Shade
}

extension SkyStudio {
    /// `size` is in pixels.
    public func strip(_ moment: SkyMoment, size: CGSize, isSnow: Bool) async -> SkyStrip? {
        var parts: [(plate: CloudPlate, amount: Float)] = []
        for part in moment.clouds { await parts.append((plate(for: part.kind), part.amount)) }
        return autoreleasepool { Self.compose(moment, size: size, isSnow: isSnow, parts: parts) }
    }

    /// Clouds that run past both sides of the window run past both sides of the strip too. The others stand on the right,
    /// clear of the words.
    private static func frame(of kind: CloudKind, in size: CGSize) -> CGRect {
        let shape = CGFloat(CloudPlate.high / CloudPlate.wide)
        let (wide, middle, foot): (CGFloat, CGFloat, CGFloat) = switch kind {
        case .fair, .broken: (0.66, 0.74, 0.90)
        case .wisps: (1.00, 0.74, 0.98)
        case .storm: (1.10, 0.76, 0.88)
        case .overcast, .rain, .snow: (1.30, 0.55, 0.92)
        case .fog: (1.30, 0.50, 1.05)
        }
        let w = size.width * wide, h = w * shape
        // The base of every cloud lies about seven tenths of the way down its picture.
        return CGRect(x: size.width * middle - w / 2, y: size.height * foot - h * 0.78, width: w, height: h)
    }

    private static func compose(_ moment: SkyMoment, size: CGSize, isSnow: Bool, parts: [(plate: CloudPlate, amount: Float)]) -> SkyStrip? {
        let w = Int(size.width), h = Int(size.height), light = Daylight(moment), pixels = Pixels(w * h * 4, 255)
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: pixels.at, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // Pictures are laid out from the top, and Core Graphics counts from the bottom.
        func place(_ image: CGImage?, _ frame: CGRect, alpha: CGFloat = 1) {
            guard let image else { return }
            context.setAlpha(alpha)
            context.draw(image, in: CGRect(x: frame.minX, y: size.height - frame.maxY, width: frame.width, height: frame.height))
        }
        context.interpolationQuality = .high
        // The band of the window from high in the sky down to the horizon, where all the colour is. Any sea would read as a dark line between strips.
        let top: CGFloat = 0.34, foot: CGFloat = 0.775, tall = size.height / (foot - top)
        let window = CGRect(x: 0, y: -top * tall, width: size.width, height: tall)
        place(Pictures.image(SkyPainter(light: light).paint(), width: SkyPainter.width, height: SkyPainter.height, opaque: true), window)
        if let main = moment.clouds.max(by: { $0.amount < $1.amount }), let plate = parts.first?.plate, let cloud = CloudPrinter(light: light).print(parts) {
            place(Pictures.image(cloud, width: plate.width, height: plate.height, opaque: false), frame(of: main.kind, in: size))
        }
        if moment.fall > 0.02 {
            let side = size.width
            place(isSnow ? Self.snow : Self.rain, CGRect(x: 0, y: size.height * 0.30, width: side, height: side * 760 / 420), alpha: CGFloat(min(moment.fall, 1)) * (isSnow ? 0.8 : 0.5))
        }
        if let front = FrontPainter(light: light).paint() { place(Pictures.image(front, width: FrontPainter.width, height: FrontPainter.height, opaque: false), window, alpha: moment.fog > 0.01 ? 1 : 0.6) }

        var shade = Shade([Float](repeating: 0, count: Shade.columns * Shade.rows))
        shade.cover(with: pixels, width: w, height: h, place: CGRect(x: 0, y: 0, width: 1, height: 1))
        return Pictures.image(pixels, width: w, height: h, opaque: true).map { SkyStrip(image: $0, shade: shade) }
    }

    private static let rain = Pictures.rain(drops: 420, long: 24...60, seed: 5)
    private static let snow = Pictures.snow(flakes: 420, size: 0.9...2.6, seed: 6)
}
