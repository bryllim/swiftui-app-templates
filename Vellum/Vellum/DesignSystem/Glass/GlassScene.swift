import QuartzCore

/// Glass on screen: a picture of the body with a picture of the reflections over it. The body breathes and the
/// reflections drift across it, and Core Animation does both without waking the app.
final class GlassScene: LayerScene {
    let root = CALayer()
    private let body = CALayer()
    private let shine = CALayer()

    private var goal: GlassRecipe?
    private var wanted: GlassRecipe?
    private var isChanging = false
    private var fetching: Task<Void, Never>?
    private var isMoving = false
    private var stir = 1.0

    /// Glass that is changing shape is drawn at most this wide, and at this width first when it's new, because
    /// a small picture is ready about twenty times sooner than a full one.
    private static let quick = 150

    init() {
        root.addSublayer(body)
        root.addSublayer(shine)
        for layer in [body, shine] {
            layer.anchorPoint = CGPoint(x: 0.5, y: GlassPainter.middle)
            layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        }
    }

    func layOut(in size: CGSize) {
        for layer in [body, shine] {
            layer.bounds = CGRect(origin: .zero, size: size)
            layer.position = CGPoint(x: size.width / 2, y: size.height * GlassPainter.middle)
        }
    }

    // MARK: Pictures

    /// - Parameter isPassing: The glass is on its way somewhere else and will have moved on by the next frame.
    func show(_ recipe: GlassRecipe, isPassing: Bool, stir: Double) {
        if stir != self.stir {
            self.stir = stir
            move(isMoving)
        }
        if isPassing {
            goal = nil
            fetching?.cancel()
            wanted = recipe.limited(to: Self.quick * 2)
            follow()
        } else if recipe != goal {
            goal = recipe
            wanted = nil
            settle(on: recipe)
        }
    }

    /// Keeps up with moving glass by always making the latest picture asked for and skipping any it missed.
    private func follow() {
        guard !isChanging else { return }
        isChanging = true
        Task {
            while let next = wanted {
                wanted = nil
                if let picture = await GlassKiln.shared.passing(next), goal == nil { set(picture, fading: nil) }
            }
            isChanging = false
        }
    }

    private func settle(on recipe: GlassRecipe) {
        fetching?.cancel()
        if let picture = GlassKiln.shared.ready(recipe) {
            set(picture, fading: body.contents == nil ? nil : 0.3)
            return
        }
        let isNew = body.contents == nil
        fetching = Task {
            if isNew, recipe.side > Self.quick, let first = await GlassKiln.shared.picture(recipe.limited(to: Self.quick)), !Task.isCancelled {
                set(first, fading: nil)
            }
            guard !Task.isCancelled, let picture = await GlassKiln.shared.picture(recipe), !Task.isCancelled else { return }
            set(picture, fading: isNew ? 0.12 : 0.45)
        }
    }

    private func set(_ picture: GlassPicture, fading: Double?) {
        for (layer, image) in [(body, picture.body), (shine, picture.shine)] {
            if let fading, layer.contents != nil {
                let fade = CABasicAnimation(keyPath: "contents")
                fade.fromValue = layer.contents
                fade.toValue = image
                fade.duration = fading
                layer.add(fade, forKey: "contents")
            } else {
                layer.removeAnimation(forKey: "contents")
            }
            layer.contents = image
        }
    }

    // MARK: Idle life

    func move(_ isMoving: Bool) {
        self.isMoving = isMoving
        for layer in [body, shine] { for key in ["wide", "tall", "turn"] { layer.removeAnimation(forKey: key) } }
        guard isMoving else { return }
        // Wider as it gets shorter, the way liquid keeps its volume.
        let swell = 0.010 * stir
        body.add(Self.sway("transform.scale.x", -swell, swell, 3.4), forKey: "wide")
        body.add(Self.sway("transform.scale.y", swell, -swell, 3.4), forKey: "tall")
        body.add(Self.sway("transform.rotation.z", -0.010 * stir, 0.010 * stir, 5.3), forKey: "turn")
        shine.add(Self.sway("transform.scale.x", -swell, swell, 3.4), forKey: "wide")
        shine.add(Self.sway("transform.scale.y", swell, -swell, 3.4), forKey: "tall")
        shine.add(Self.sway("transform.rotation.z", -0.045 * stir, 0.045 * stir, 4.7), forKey: "turn")
    }

    /// Back and forth for ever, added to whatever the layer is already doing.
    static func sway(_ path: String, _ low: Double, _ high: Double, _ duration: Double, from start: Double = 0) -> CABasicAnimation {
        let sway = CABasicAnimation(keyPath: path)
        sway.fromValue = low
        sway.toValue = high
        sway.duration = duration
        sway.timeOffset = start
        sway.autoreverses = true
        sway.repeatCount = .infinity
        sway.isAdditive = true
        sway.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return sway
    }
}
