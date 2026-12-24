import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The app icon, drawn from the same light as everything else: a sphere
/// half lit, on black.
struct AppIconArtwork: View {
    var body: some View {
        ZStack {
            Room(brightness: 0, warmth: 0.8, height: 0.5)
            LightDisc(diameter: 620, warmth: 0.8, level: 0.5, filling: .phase)
                .rotationEffect(.degrees(-32))
        }
        .frame(width: 1024, height: 1024)
        .clipped()
        .environment(\.palette, .dark)
    }

    /// Opaque, because the App Store refuses icons with an alpha channel.
    @MainActor
    static func png() -> Data? {
        let renderer = ImageRenderer(content: AppIconArtwork())
        renderer.scale = 1
        renderer.isOpaque = true
        guard let image = renderer.cgImage,
              let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        guard let opaque = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, opaque, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

#Preview("App icon") {
    AppIconArtwork().scaleEffect(0.3).frame(width: 308, height: 308).clipShape(.rect(cornerRadius: 68))
}
