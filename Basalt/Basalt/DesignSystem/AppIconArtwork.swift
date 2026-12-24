#if DEBUG
import ImageIO
import Relief
import SwiftUI
import UniformTypeIdentifiers

/// The app icon: the stone, larger than the picture has room for the rings of, with the light from the upper left.
/// It is painted by the same code as the rest of the app. The pale one is
/// the icon, because there the stone can be made out at any size; the dark one is for a dark home screen.
enum AppIconArtwork {
    private static let side: CGFloat = 1_024

    @MainActor
    static func png(isDark: Bool) -> Data? {
        // Painted as if it were a small piece of sand seen close to, so the grain is as coarse as it would be.
        let scale: CGFloat = 6.4, size = side / scale, centre = CGPoint(x: 75, y: 77)
        let outline = Pebble.egg.outline(radius: 41)
        let sand = SandPainter.picture(SandScene(
            size: CGSize(width: size, height: size), scale: scale, isDark: isDark,
            plots: [.init(centre: centre, outline: outline, rings: 16, spacing: 7.4, isFrayed: false)],
            light: .init(bearing: SandScenes.bearing, height: isDark ? 27 : 22, strength: isDark ? 1.5 : 0.92), pool: CGPoint(x: 0.36, y: 0.34), reach: 190))
        let scene = StoneScene(outline: outline, finish: StoneFinish(wet: 1, key: 1.15, fill: 1.2, rim: 0.4), scale: scale, isDark: isDark,
                               bearing: SandScenes.bearing)
        guard let sand, let stone = StonePainter.picture(scene),
              let context = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: sand.colorSpace ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.draw(sand, in: CGRect(x: 0, y: 0, width: side, height: side))
        let width = CGFloat(stone.width)
        context.draw(stone, in: CGRect(x: centre.x * scale - width / 2, y: side - centre.y * scale - width / 2, width: width, height: width))
        guard let picture = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, picture, nil)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
#endif
