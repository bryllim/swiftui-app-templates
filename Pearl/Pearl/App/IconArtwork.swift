#if DEBUG
import SwiftUI

/// The app icon, drawn from the same pearl as everything else.
/// Run with `-renderIcon yes` to write a fresh 1024-pixel PNG into the app's Documents folder.
struct IconArtwork: View {
    var body: some View {
        ZStack {
            Color.black
            PearlSphere(light: PearlMood.bright.light, isResting: false).frame(width: 740)
        }
        .frame(width: 1024, height: 1024)
        .environment(\.colorScheme, .dark)
    }

    @MainActor
    static func export() {
        let renderer = ImageRenderer(content: IconArtwork())
        renderer.isOpaque = true
        guard let image = renderer.cgImage else { return }
        let url = URL.documentsDirectory.appending(path: "AppIcon.png")
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }
}

#Preview("Icon") {
    IconArtwork().scaleEffect(0.3)
}
#endif
