import Relief
import SwiftUI

/// Smooth sand lit alike all the way down, for places that scroll.
struct EvenSand: View {
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            Developed(picture: .sand(.even(size: proxy.size, scale: max(displayScale, 2), isDark: palette.isDark)))
        }
        .background(palette.ground.color)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension SandScene {
    /// Sand for a place that scrolls, or for a small tray in a sheet.
    static func even(size: CGSize, scale: CGFloat, isDark: Bool, plots: [Plot] = [], furrows: Furrows? = nil, top: CGFloat = 0) -> SandScene {
        SandScene(size: size, scale: scale, isDark: isDark, plots: plots, furrows: furrows,
                  light: .init(bearing: SandScenes.bearing, height: 22, strength: 1), origin: CGPoint(x: 0, y: top), isEven: true)
    }
}

/// The ground every place other than home stands on: sand, whatever the place shows, and the low row.
struct SandPage<Content: View>: View {
    var router: Router
    var pebble: Pebble
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                BottomBar(router: router, pebble: pebble).padding(.bottom, 10)
            }
            .background { EvenSand() }
    }
}

/// A page of rows with its name at the top, which scrolls away with them.
struct ScrollPage<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).textStyle(.display).foregroundStyle(palette.text.color).layOnSand(palette)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 6)
                    .padding(.bottom, Metrics.medium)
                content
            }
            .padding(.horizontal, Metrics.margin)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .fadingEdges(top: 14, bottom: 34)
    }
}

extension View {
    /// Lets what scrolls sink into the sand at either end instead of being cut off.
    func fadingEdges(top: CGFloat, bottom: CGFloat) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
            }
        }
    }
}

/// A shallow line drawn in the sand between two things.
struct SandLine: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Rectangle().fill(palette.hairline.color).frame(height: 1)
    }
}
