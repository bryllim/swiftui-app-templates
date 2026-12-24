import SwiftUI

/// Lines where words will be. The light in them rises and falls slowly while they wait.
struct PlaceholderLines: View {
    /// Each line as a share of the width.
    let widths: [CGFloat]
    let style: TypeStyle
    @Shades private var shades

    init(_ widths: [CGFloat], _ style: TypeStyle) {
        self.widths = widths
        self.style = style
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(widths.indices, id: \.self) { index in
                Text("L")
                    .typeset(style)
                    .hidden()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(shades.hairline)
                                .frame(width: proxy.size.width * widths[index], height: proxy.size.height * 0.34)
                                .frame(maxHeight: .infinity)
                        }
                    }
            }
        }
        .modifier(Pulse())
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

/// The slow brightening and dimming of anything that stands in for content still on its way.
struct Pulse: ViewModifier {
    @State private var isLit = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isLit ? 0.95 : 0.45)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { isLit = true }
            }
    }
}

extension View {
    /// Text that is known, or as good as known, before it may be shown. A bar stands in for it, and because the
    /// text itself takes up the room, nothing moves when it arrives.
    func waiting(_ isWaiting: Bool, _ style: TypeStyle) -> some View {
        opacity(isWaiting ? 0 : 1)
            .overlay(alignment: .topLeading) { if isWaiting { PlaceholderLines([1], style) } }
    }
}
