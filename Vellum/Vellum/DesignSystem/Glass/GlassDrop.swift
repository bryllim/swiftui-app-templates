import SwiftUI

/// The character: a drop of glass that takes its shape from a mood and its colour from the light around it.
/// It has no face. What it says, it says by how it stands and how much light it holds.
struct GlassDrop: View {
    enum Poise: Equatable {
        case mood(MoodBlend)
        /// Nothing chosen yet.
        case waiting
        /// The button that opens a new page: round, clear, and lit by the mood on screen.
        case writing(MoodBlend)
        /// Something went wrong. The light has gone out of it.
        case dimmed
        /// A page has just been kept.
        case kept(MoodBlend)
    }

    var poise: Poise
    /// The space it's given. The glass fills a little over half, and the rest is for its shadow and light.
    var size: CGFloat
    /// Where it is on the screen, which decides the part of the sky it bends.
    var place = MapPoint(x: 0.5, y: 0.5)
    /// Small drops in lists are one still picture, shared by every drop like them.
    var isLive = true
    /// The light it's standing in, when that isn't simply its own mood.
    var sky: MoodBlend?
    /// Where the brightest reflection comes from, in glass radii from the middle.
    var light = CGPoint(x: -0.52, y: -0.82)
    /// Something outside is moving it, so it has to keep up rather than look its best.
    var isHeld = false
    /// Lets a finger on the glass pull the reflection after it.
    var isTouchable = false

    @State private var touch: CGPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    static func mood(_ mood: Mood) -> Poise { .mood(MoodBlend(mood)) }

    var body: some View {
        Group {
            if isLive {
                GlassFrame(
                    form: form, blend: blend, light: touch ?? light, goal: recipe, isHeld: isHeld || touch != nil
                )
                .animation(shapeAnimation, value: poise)
            } else {
                StillGlass(recipe: recipe)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle().inset(by: size * 0.16))
        .gesture(follow, isEnabled: isTouchable)
        .accessibilityHidden(true)
    }

    /// The writing button only ever changes colour, and one finished picture fading into the next does that.
    private var shapeAnimation: Animation? {
        if case .writing = poise { return nil }
        return reduceMotion ? nil : .spring(response: 0.62, dampingFraction: 0.78)
    }

    private var follow: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let radius = GlassPainter.radius, middle = GlassPainter.middle
                let reach = CGPoint(x: (value.location.x / size - 0.5) / radius, y: (value.location.y / size - middle) / radius)
                // Kept near the rim, where a curved surface would show it.
                let length = max(0.35, hypot(reach.x, reach.y))
                withAnimation(reduceMotion ? nil : Motion.quick) { touch = CGPoint(x: reach.x / length * 0.97, y: reach.y / length * 0.97) }
            }
            .onEnded { _ in withAnimation(reduceMotion ? nil : Motion.glass) { touch = nil } }
    }

    /// Large glass has nothing on it finer than two pixels to the point can show.
    private var recipe: GlassRecipe {
        let scale = size > 150 ? min(2, displayScale) : displayScale
        return GlassRecipe(
            form: form, blend: blend, lightAngle: atan2(light.y, light.x), place: place, isDark: scheme == .dark,
            side: Int(size * scale)
        )
    }

    private var blend: MoodBlend {
        if let sky { return sky }
        return switch poise {
        case .mood(let blend), .kept(let blend), .writing(let blend): blend
        case .waiting, .dimmed: MoodBlend(.clear)
        }
    }

    private var shape: MoodBlend {
        switch poise {
        case .mood(let blend), .kept(let blend): blend
        case .waiting, .writing, .dimmed: MoodBlend(.calm)
        }
    }

    private var form: GlassForm {
        var form = GlassForm(blend: shape)
        switch poise {
        case .mood: break
        case .writing: form = GlassForm(glow: 1.1, stir: 0.8)
        case .waiting: form = GlassForm(width: 0.92, height: 0.92, stir: 1)
        case .dimmed: form = GlassForm(width: 1.06, height: 0.88, fullness: 2.3, hang: 0.05, glow: 0.32, stir: 0.2)
        case .kept:
            form.glow = 1.7
            form.width *= 1.05
            form.height *= 1.05
        }
        return form
    }
}

/// Glass that can change shape. SwiftUI works out the shapes in between, and each is drawn small and quickly.
/// Once the shape has arrived where it was going, the finished picture takes over and nothing more is drawn.
private struct GlassFrame: View, Animatable {
    var form: GlassForm
    var blend: MoodBlend
    var light: CGPoint
    /// What it will look like when it gets there.
    let goal: GlassRecipe
    let isHeld: Bool
    @Environment(\.isAtRest) private var isAtRest

    nonisolated var animatableData: AnimatablePair<AnimatablePair<AnimatableNumbers, AnimatableNumbers>, CGPoint.AnimatableData> {
        get {
            AnimatablePair(
                AnimatablePair(AnimatableNumbers(values: form.values), AnimatableNumbers(values: blend.shares)),
                light.animatableData
            )
        }
        set {
            form.values = newValue.first.first.values
            blend = MoodBlend(shares: newValue.first.second.values)
            light.animatableData = newValue.second
        }
    }

    var body: some View {
        let now = GlassRecipe(
            form: form, blend: blend, lightAngle: atan2(light.y, light.x), place: goal.place, isDark: goal.isDark, side: goal.side
        )
        LayerHost<GlassScene>(isMoving: !isAtRest) { scene in
            scene.show(now, isPassing: isHeld || now != goal, stir: goal.form.stir)
        }
    }
}

/// One picture that never changes. Drawn again only when the recipe is new to the kiln.
private struct StillGlass: View {
    let recipe: GlassRecipe
    @State private var picture: GlassPicture?

    var body: some View {
        let shown = GlassKiln.shared.ready(recipe) ?? picture
        ZStack {
            if let shown {
                Image(decorative: shown.body, scale: 1).resizable()
                Image(decorative: shown.shine, scale: 1).resizable()
            }
        }
        .task(id: recipe) { picture = await GlassKiln.shared.picture(recipe) }
    }
}
