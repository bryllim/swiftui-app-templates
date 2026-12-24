import QuartzCore

/// The aura on screen: a ground, and a few soft lights that are set once and only ever slide about.
///
/// A change of mood lays the new sky over the old one and fades it in, so nothing is drawn while it happens.
final class AuraScene: LayerScene {
    let root = CALayer()
    private var skies: [Sky] = []
    private var field: AuraField?
    private var presence = 1.0
    private var size = CGSize.zero
    private var isMoving = false

    /// - Parameter fading: How long the change takes. Nil to keep up with a finger.
    func show(_ field: AuraField, presence: Double, fading: Double?) {
        if field != self.field {
            self.field = field
            if let fading, !skies.isEmpty { turn(to: field, over: fading) } else { follow(field) }
        }
        if presence != self.presence || skies.count == 1 {
            self.presence = presence
            CATransaction.begin()
            CATransaction.setAnimationDuration(fading ?? 0)
            for sky in skies { sky.lights.opacity = Float(presence) }
            CATransaction.commit()
        }
    }

    private func follow(_ field: AuraField) {
        if let sky = skies.last {
            sky.paint(field)
            sky.layOut(field, in: size)
        } else {
            add(field)
        }
    }

    private func add(_ field: AuraField) {
        let sky = Sky(field)
        sky.root.frame = CGRect(origin: .zero, size: size)
        sky.lights.opacity = Float(presence)
        sky.layOut(field, in: size)
        sky.move(isMoving, field, in: size)
        root.addSublayer(sky.root)
        skies.append(sky)
    }

    private func turn(to field: AuraField, over duration: Double) {
        add(field)
        guard let sky = skies.last else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak sky] in
            MainActor.assumeIsolated {
                guard let self, let sky, let index = self.skies.firstIndex(where: { $0 === sky }) else { return }
                // Everything under a sky that has fully arrived is out of sight.
                self.skies[..<index].forEach { $0.root.removeFromSuperlayer() }
                self.skies.removeFirst(index)
            }
        }
        sky.root.add(fade, forKey: "arrive")
        CATransaction.commit()
        // Flicking through the pile can ask for a new sky many times a second.
        while skies.count > 4 { skies.removeFirst().root.removeFromSuperlayer() }
    }

    func layOut(in size: CGSize) {
        guard size != self.size else { return }
        self.size = size
        guard let field else { return }
        for sky in skies {
            sky.root.frame = CGRect(origin: .zero, size: size)
            sky.layOut(field, in: size)
            sky.move(isMoving, field, in: size)
        }
    }

    func move(_ isMoving: Bool) {
        self.isMoving = isMoving
        guard let field else { return }
        for sky in skies { sky.move(isMoving, field, in: size) }
    }
}

/// One mood's worth of light.
@MainActor
private final class Sky {
    let root = CAGradientLayer()
    let lights = CALayer()
    private var spots: [CAGradientLayer] = []

    init(_ field: AuraField) {
        root.addSublayer(lights)
        root.masksToBounds = true
        paint(field)
    }

    func paint(_ field: AuraField) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.colors = [Self.color(field.top, 1), Self.color(field.bottom, 1)]
        while spots.count < field.lights.count {
            let spot = CAGradientLayer()
            spot.type = .radial
            spot.startPoint = CGPoint(x: 0.5, y: 0.5)
            spot.endPoint = CGPoint(x: 1, y: 1)
            lights.addSublayer(spot)
            spots.append(spot)
        }
        for (spot, light) in zip(spots, field.lights) {
            let steps = light.hollow > 0 ? 48 : 22
            let distances = (0...steps).map { Double($0) / Double(steps) }
            spot.locations = distances.map { NSNumber(value: $0) }
            spot.colors = distances.map { Self.color(light.color, light.strength * light.fade($0)) }
        }
        CATransaction.commit()
    }

    private static func color(_ rgb: SIMD3<Double>, _ opacity: Double) -> CGColor {
        CGColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: opacity)
    }

    func layOut(_ field: AuraField, in size: CGSize) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lights.frame = CGRect(origin: .zero, size: size)
        for (spot, light) in zip(spots, field.lights) {
            spot.bounds = CGRect(x: 0, y: 0, width: light.width * size.width * 2, height: light.height * size.height * 2)
            spot.position = CGPoint(x: light.x * size.width, y: light.y * size.height)
        }
        CATransaction.commit()
    }

    /// Every light wanders on its own slow loop, so the whole never repeats.
    func move(_ isMoving: Bool, _ field: AuraField, in size: CGSize) {
        for (spot, light) in zip(spots, field.lights) {
            spot.removeAnimation(forKey: "across")
            spot.removeAnimation(forKey: "up")
            guard isMoving, size.width > 0 else { continue }
            let across = light.drift.width * size.width, up = light.drift.height * size.height
            if across != 0 {
                spot.add(GlassScene.sway("position.x", -across, across, light.period, from: light.period * 0.5), forKey: "across")
            }
            if up != 0 {
                spot.add(GlassScene.sway("position.y", -up, up, light.period * 1.3, from: light.period * 0.65), forKey: "up")
            }
        }
    }
}
