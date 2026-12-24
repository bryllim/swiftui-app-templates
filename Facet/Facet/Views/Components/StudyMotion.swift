import SwiftUI

/// Where a word goes once it is answered: into the stone as light, or down and out of sight as it was.
struct Departing: ViewModifier, Animatable {
    var amount: CGFloat
    var isLit: Bool
    var distance: CGFloat

    nonisolated var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(isLit ? 1 - amount * 0.82 : 1 - amount * 0.04)
            .offset(y: isLit ? -distance * amount * amount : 26 * amount)
            .blur(radius: amount * (isLit ? 7 : 12))
            .opacity(1 - Double(isLit ? amount * amount * amount : amount))
    }
}

/// A line of light along the edge of the screen a drag is heading for.
struct EdgeLight: View {
    var aim: Grade?
    var strength: CGFloat

    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            if let aim {
                let isUpright = aim == .again || aim == .good, length = (isUpright ? proxy.size.height : proxy.size.width) * (0.2 + 0.6 * strength)
                LinearGradient(colors: [.clear, palette.text.color, .clear], startPoint: isUpright ? .top : .leading, endPoint: isUpright ? .bottom : .trailing)
                    .frame(width: isUpright ? 2.5 : length, height: isUpright ? length : 2.5)
                    .position(x: aim == .again ? 1.5 : aim == .good ? proxy.size.width - 1.5 : proxy.size.width / 2,
                              y: aim == .easy ? 1.5 : aim == .hard ? proxy.size.height - 1.5 : proxy.size.height / 2)
                    .opacity(Double(strength))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
