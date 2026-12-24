import SwiftUI

/// A page opening out to the edges of the screen, from the glass button or from the sheet pulled down.
struct Opening: ViewModifier, Animatable {
    /// 0 is where it starts from, 1 is the whole screen.
    var progress: Double
    let origin: PageOrigin

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .mask {
                GeometryReader { proxy in
                    let insets = proxy.safeAreaInsets
                    let whole = CGRect(x: 0, y: 0, width: proxy.size.width, height: proxy.size.height + insets.top + insets.bottom)
                    let start = start(in: whole, top: insets.top)
                    let rect = CGRect(
                        x: start.minX * (1 - progress), y: start.minY * (1 - progress),
                        width: start.width + (whole.width - start.width) * progress,
                        height: start.height + (whole.height - start.height) * progress
                    )
                    RoundedRectangle(cornerRadius: (34 + 14 * progress) * (1 - smoothstep(0.92, 1, progress)), style: .continuous)
                        .frame(width: max(0, rect.width), height: max(0, rect.height))
                        .offset(x: rect.minX, y: rect.minY)
                        .frame(width: whole.width, height: whole.height, alignment: .topLeading)
                        .ignoresSafeArea()
                }
            }
            // The pulled sheet is already there to be taken over from. The button isn't a page, so it takes longer.
            .opacity(smoothstep(0, isPulled ? 0.12 : 0.22, progress))
    }

    private var isPulled: Bool { if case .pull = origin { true } else { false } }

    private func start(in whole: CGRect, top: CGFloat) -> CGRect {
        switch origin {
        case .pull(let distance): PulledSheet.frame(pull: distance, top: top + PagesScreen.header, width: whole.width)
        case .button: CGRect(x: whole.midX - 36, y: whole.maxY - 122, width: 72, height: 72)
        }
    }
}

extension AnyTransition {
    static func opening(from origin: PageOrigin) -> AnyTransition {
        .modifier(active: Opening(progress: 0, origin: origin), identity: Opening(progress: 1, origin: origin))
    }
}
