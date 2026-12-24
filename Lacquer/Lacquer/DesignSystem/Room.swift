import SwiftUI

/// The room and the plinth in it. `tilt` is the camera: 0 looks across at the shelf, 1 looks down on the deck.
struct Room: View, Animatable {
    var layout: StageLayout
    var tilt: Double
    /// How much of the lamp is on. It goes down when there is nothing to light.
    var lamp = 1.0
    /// How far down the page has been read. The room goes up with it.
    var scroll: CGFloat = 0
    /// No room at all, just its darkness or its light, for long lists.
    var isPlain = false
    /// Looks down on a plinth whose front edge is where the shelf's is, leaving the same room for words.
    var isForMessage = false

    @Environment(\.palette) private var palette

    nonisolated var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(tilt, scroll) }
        set { (tilt, scroll) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let back = layout.plinthBack(tilt), front = layout.plinthFront(isForMessage ? tilt - 1 : tilt), night = palette.isNight
        let height = layout.size.height, width = layout.size.width
        ZStack(alignment: .top) {
            palette.ground
            // The lamp on the wall behind the record.
            RadialGradient(stops: Self.falloff(night ? 0.115 * lamp : 0.055), center: UnitPoint(x: 0.34, y: (layout.facing.y - layout.shelfRadius * 0.45) / height),
                           startRadius: 0, endRadius: width * 0.92)
                .offset(y: -scroll)
                .opacity(1 - tilt)
            // The top of the plinth.
            ZStack {
                Rectangle().fill(LinearGradient(colors: night ? [Color(white: 0.078), Color(white: 0.052)] : [Color(white: 0.955), Color(white: 0.99)], startPoint: .top, endPoint: .bottom))
                RadialGradient(stops: Self.falloff(night ? 0.095 * lamp : 0), center: UnitPoint(x: 0.26, y: 0.30 + 0.09 * tilt), startRadius: 0, endRadius: width * 1.3)
            }
            .frame(height: max(front - back, 1))
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(night ? 0.05 : 0)).frame(height: 0.5).opacity(1 - tilt) }
            .overlay(alignment: .top) {
                // Where the plinth meets the wall.
                LinearGradient(colors: [.black.opacity(night ? 0.30 : 0.075), .clear], startPoint: .top, endPoint: .bottom).frame(height: 26).opacity(1 - tilt)
            }
            .offset(y: back - scroll)
            // Its front, turned away from the lamp.
            LinearGradient(colors: night ? [Color(white: 0.028), Color(white: 0.020)] : [Color(white: 0.865), Color(white: 0.925)], startPoint: .top, endPoint: .bottom)
                .frame(height: max(height - front + scroll, 0) + 80)
                .overlay(alignment: .top) {
                    // A polished edge.
                    LinearGradient(stops: [.init(color: .white.opacity(night ? 0.34 : 1), location: 0.10), .init(color: .white.opacity(night ? 0.05 : 0.75), location: 0.9)],
                                   startPoint: .leading, endPoint: .trailing).frame(height: 1).opacity(night ? 1 - tilt * 0.75 : 1)
                }
                .offset(y: front - scroll)
            palette.ground.opacity(isPlain ? 1 : 0)
            if night { Grain(strength: 0.012) }
        }
        .frame(width: width, height: height, alignment: .top)
        .accessibilityHidden(true)
    }

    /// Bright in the middle, with no edge to see.
    private static func falloff(_ peak: Double) -> [Gradient.Stop] {
        (0...14).map { step in
            let x = Double(step) / 14
            return Gradient.Stop(color: .white.opacity(peak * (exp(-x * x * 4.2) - exp(-4.2)) / (1 - exp(-4.2))), location: x)
        }
    }
}
