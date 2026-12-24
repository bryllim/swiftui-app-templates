import SwiftUI

/// A stone lying on the page, with its shadow and the light it throws.
///
/// Touch it and it turns with the finger, with a lamp held where the finger is. Let go and it comes back to rest.
struct StoneView: View {
    var look: StoneLook
    /// The width of the stone itself. The picture around it is larger, to leave room for glow and shadow.
    var diameter: CGFloat
    var castsLight = true
    var isTouchable = true
    /// Where it is turned to when first seen, as a rotation in radians about each axis.
    var entrance = SIMD3<Float>(-0.25, 0.7, 0)
    /// Change `count` to nudge it.
    var nudge = Nudge()

    struct Nudge: Hashable {
        var count = 0
        /// Whether light goes in as well.
        var isLit = false
    }

    @State private var table = Turntable()
    @GestureState private var isHeld = false
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            if let stage = table.stage {
                StageView(stage: stage, share: StoneMeasure.picture / StoneMeasure.cast)
                    .frame(width: size * StoneMeasure.cast, height: size * StoneMeasure.cast)
            }
            if let cast = table.still?.cast ?? table.draft?.cast {
                Image(decorative: cast, scale: 1).resizable().interpolation(.high)
                    .frame(width: size * StoneMeasure.cast, height: size * StoneMeasure.cast)
            }
            if let picture = table.draft?.stone {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high)
                    .frame(width: side, height: side)
            }
            if let picture = table.still?.stone {
                Image(decorative: picture, scale: 1).resizable().interpolation(.high)
                    .frame(width: side, height: side)
                    .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22)), removal: .identity))
            }
        }
        .frame(width: diameter, height: diameter)
        .background { ticker }
        .contentShape(.circle)
        .gesture(turning, including: isTouchable ? .all : .none)
        .onChange(of: request, initial: true) { _, request in
            table.show(request.look, in: request.frame, entrance: entrance, isStill: reducesMotion)
        }
        .onChange(of: isHeld) { _, isHeld in
            // Also covers a scroll view taking the touch away, which never ends the gesture.
            if !isHeld { table.release() }
        }
        .onChange(of: nudge) { _, nudge in
            guard !reducesMotion else { return }
            table.nudge(nudge.isLit ? [-0.6, 2.6, 0] : [0.5, -0.5, 0], light: nudge.isLit ? 1 : 0)
        }
        .accessibilityHidden(true)
    }

    /// How large it is drawn, within the room it was given.
    private var size: CGFloat { diameter * StoneMeasure.fit(look.choice.cut) }
    private var side: CGFloat { size * StoneMeasure.picture }

    private struct Request: Equatable {
        var look: StoneLook
        var frame: Turntable.Frame
    }

    private var request: Request {
        Request(look: look, frame: Turntable.Frame(pixels: Int((side * scale).rounded()), isDark: palette.isDark,
                                                   ground: castsLight ? Float(palette.ground.green) : nil))
    }

    /// Calls the turntable once a frame, and only while there is something to move.
    private var ticker: some View {
        TimelineView(.animation(paused: !table.isMoving)) { timeline in
            Color.clear.onChange(of: timeline.date) { _, now in table.tick(now) }
        }
    }

    private var turning: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isHeld) { _, isHeld, _ in isHeld = true }
            .onChanged { value in
                guard !reducesMotion else { return }
                let size = Float(max(diameter, 1))
                table.drag(by: SIMD2(Float(value.translation.width), Float(value.translation.height)) / size,
                           at: SIMD2(Float(value.location.x), Float(value.location.y)) / size * 2 - 1)
            }
    }
}
