import Relief
import SwiftUI

/// A tray of the same sand, let into a sheet.
struct SandTray<Content: View>: View {
    var height: CGFloat
    /// The stones in it, given its width.
    var plots: (CGFloat) -> [SandScene.Plot]
    @ViewBuilder var content: (CGFloat) -> Content

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale
    @Environment(\.isOutlined) private var isOutlined

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if !isOutlined {
                    palette.ground.color
                    Developed(picture: .sand(.even(size: proxy.size, scale: max(displayScale, 2), isDark: palette.isDark, plots: plots(proxy.size.width))),
                              fade: Motion.settle)
                } else {
                    Rectangle().fill(MarkStyle(strength: 0.4))
                }
                content(proxy.size.width)
            }
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay {
                // The lip of the tray: dark on the side the light comes from, lit on the other.
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.black.opacity(palette.isDark ? 0.8 : 0.22), .clear, palette.rim.color],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
        }
        .frame(height: height)
    }
}

extension GardenLayout {
    /// One stone by itself in the middle of a tray, larger than in the garden and to the same scale.
    static func single(_ pebble: Pebble, minutes: Int, centre: CGPoint, scale: CGFloat) -> SandScene.Plot {
        .init(centre: centre, outline: pebble.outline(radius: radius(minutes: minutes) * scale), rings: rings(minutes: minutes), spacing: spacing * scale)
    }
}
