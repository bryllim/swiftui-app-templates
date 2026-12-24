import CoreGraphics
import Pressroom

/// One flat picture of a record in the app's own light, for places that cannot see through it, such as the lock screen.
enum RecordPortrait {
    /// `side` is in pixels. Slow enough to be kept off the main thread.
    static func image(of look: RecordLook, side: Int) -> CGImage? {
        guard side > 32, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let lamp = CGGradient(colorSpace: space, colorComponents: [0.34, 0.34, 0.35, 1, 0.15, 0.15, 0.155, 1, 0.05, 0.05, 0.053, 1], locations: [0, 0.5, 1], count: 3) else { return nil }
        let size = CGFloat(side), radius = Int(size * 0.455), press = Press(look.pressing, studio: Studio(.deck, .night), radius: radius)
        // The lamp is up and to the left, as it is everywhere else. Here y runs up.
        context.drawRadialGradient(lamp, startCenter: CGPoint(x: size * 0.34, y: size * 0.68), startRadius: 0, endCenter: CGPoint(x: size * 0.40, y: size * 0.60), endRadius: size * 0.92, options: .drawsAfterEndLocation)
        func lay(_ image: CGImage?, _ width: CGFloat, _ mode: CGBlendMode, x: CGFloat = 0, y: CGFloat = 0, alpha: CGFloat = 1) {
            guard let image else { return }
            context.setBlendMode(mode)
            context.setAlpha(alpha)
            context.draw(image, in: CGRect(x: (size - width) / 2 + x, y: (size - width) / 2 - y, width: width, height: width))
        }
        let disc = CGFloat(radius * 2 + 2), reach = CGFloat(radius)
        lay(press.pool(softness: 0.22), disc * CGFloat(Press.poolSpread), .plusLighter, x: reach * RecordPool.offset.width, y: reach * RecordPool.offset.height, alpha: 0.34 - 0.20 * look.brightness)
        lay(press.resin(), disc, .multiply)
        lay(press.standing(), disc, .plusLighter)
        let label = Int(Float(radius * 2) * Disc.label)
        lay(LabelArt.image(look.label, diameter: label), CGFloat(label), .normal)
        return context.makeImage()
    }
}
