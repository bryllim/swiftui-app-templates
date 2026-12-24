import SwiftUI

/// The pearl, shaded rather than painted. Each band of brightness is the outline a cap of the sphere
/// really has when seen from the front, so the terminator bends the way it does on a real ball
/// whichever way the light comes from.
///
/// The view is as wide as the pearl. Its glow and shadow fall outside the frame.
struct PearlSphere: View, Animatable {
    var light: PearlLight
    /// The pool of shadow or light on the surface under it. Off when the pearl is only a mark.
    var isResting = true
    @Environment(\.colorScheme) private var scheme

    init(light: PearlLight, isResting: Bool = true) {
        self.light = light
        self.isResting = isResting
    }

    nonisolated var animatableData: PearlLight.Vector {
        get { light.animatableData }
        set { light.animatableData = newValue }
    }

    /// Room around the pearl for its glow and shadow, as a share of its width.
    private static let margin = 0.6

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let painter = PearlPainter(light: light, isDark: scheme == .dark, isResting: isResting)
            Canvas { context, size in
                let radius = side / 2
                painter.draw(in: context, centre: CGPoint(x: size.width / 2, y: size.height / 2), radius: radius)
            }
            .frame(width: side * (1 + 2 * Self.margin), height: side * (1 + 2 * Self.margin))
            .overlay {
                if side > 90 { Grain(strength: 0.025).frame(width: side, height: side).clipShape(Circle()) }
            }
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .allowsHitTesting(false)
    }
}
