import QuartzCore
import SkyEngine

/// The window itself, as a stack of plain layers: sky, stars, moon, cloud, weather, fog.
///
/// Layers are used because the drift and the rain never stop. Handed to Core Animation once, they are moved by the
/// system's own renderer, and the app does no work at all while nothing changes.
@MainActor
final class SkyLayers {
    let root = CALayer()
    private let sky = CALayer(), stars = CALayer(), moon = CALayer()
    private let cloud = CALayer(), early = CALayer(), late = CALayer(), glow = CALayer()
    private let far = CALayer(), near = CALayer(), fall = CALayer(), fallMask = CAGradientLayer(), front = CALayer()
    private let starMask = CAGradientLayer()
    private var isStill = false
    private var isFinal = false
    private var falling: Fall?
    private var moonPhase = -1.0
    private var size = CGSize.zero
    private var isFoggy = false
    private var cloudScale: CGFloat = 1

    private enum Fall { case rain, snow }

    init() {
        root.masksToBounds = true
        cloud.addSublayer(early)
        cloud.addSublayer(late)
        cloud.addSublayer(glow)
        fall.addSublayer(far)
        fall.addSublayer(near)
        fall.mask = fallMask
        stars.mask = starMask
        late.opacity = 0
        glow.opacity = 0
        for layer in [sky, stars, moon, cloud, front, fall] { root.addSublayer(layer) }
        for layer in [sky, early, late, glow, front] { layer.contentsGravity = .resize }
    }

    /// What besides the frame decides the picture.
    struct Extras: Equatable {
        var moonPhase: Double
        var isSnow: Bool
        /// Where the stars have turned to, in degrees.
        var starTurn: Double
        var isStill: Bool
        /// Where the words are, in shares of the window: the moon dims as it goes behind them.
        var words: CGRect
        /// Size of the cloud, 1 filling the window.
        var scale: CGFloat = 1
    }

    // MARK: Updating

    func resize(to size: CGSize) {
        guard size != self.size, size.width > 0 else { return }
        self.size = size
        quietly {
            root.frame = CGRect(origin: .zero, size: size)
            sky.frame = root.bounds
            front.frame = root.bounds
            let place = Outlook.cloud(in: size)
            cloud.frame = CGRect(x: place.minX * size.width, y: place.minY * size.height, width: place.width * size.width, height: place.height * size.height)
            for layer in [early, late, glow] { layer.frame = cloud.bounds }
            fall.frame = root.bounds
            fallMask.frame = root.bounds
            // Rain begins inside the base of the cloud and is lost in the haze over the water.
            fallMask.locations = [0.55, 0.66, 0.80, 0.93]
            fallMask.colors = [0, 1, 0.8, 0].map { CGColor(gray: 0, alpha: $0) }
            let side = size.height * 1.5
            stars.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            stars.position = CGPoint(x: size.width * 0.5, y: size.height * 0.30)
        }
        falling = nil
    }

    /// Moves what hangs in the sky, the cloud and all that falls from it, while the sky itself stays put. Fog lies on the
    /// ground, so it only ever moves down.
    func hang(by distance: CGFloat) {
        let middle = Outlook.cloud(in: size).midY * size.height
        quietly {
            cloud.position.y = middle + distance
            cloud.transform = CATransform3DMakeScale(cloudScale, cloudScale, 1)
            fall.position.y = size.height / 2 + distance
            front.position.y = size.height / 2 + (isFoggy ? max(distance, 0) : distance)
        }
    }

    /// Touched, vapour parts: the cloud swells and thins, then slowly draws itself together again.
    func touch() {
        let thin = CAKeyframeAnimation(keyPath: "opacity")
        thin.values = [1, 0.66, 1]
        thin.keyTimes = [0, 0.22, 1]
        thin.duration = isStill ? 0.5 : 1.6
        thin.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        cloud.add(thin, forKey: "thin")
        guard !isStill else { return }
        let swell = CAKeyframeAnimation(keyPath: "transform.scale")
        swell.values = [cloudScale, cloudScale * 1.045, cloudScale]
        (swell.keyTimes, swell.duration, swell.timingFunctions) = (thin.keyTimes, thin.duration, thin.timingFunctions)
        cloud.add(swell, forKey: "swell")
    }

    func show(_ frame: SkyFrame, _ extras: Extras) {
        let arrived = frame.isFinal && !isFinal && early.contents != nil
        let mode: Fall? = frame.moment.fall > 0.02 ? (extras.isSnow ? .snow : .rain) : nil
        if arrived || extras.isStill {
            // The finished cloud comes up through the sketch instead of snapping into place.
            let fade = CATransition()
            fade.duration = extras.isStill ? 0.2 : 0.7
            early.add(fade, forKey: "arrive")
        }
        cloudScale = extras.scale
        isFinal = frame.isFinal
        isFoggy = frame.moment.fog > 0.01
        quietly {
            sky.contents = frame.sky
            early.contents = frame.cloud
            late.contents = frame.later
            glow.contents = frame.glow
            front.contents = frame.front
            fall.opacity = min(frame.moment.fall * 1.15, 1) * Self.lit(frame)
            showMoon(frame.moment, extras)
            showStars(frame.moment, turn: extras.starTurn)
        }
        if mode != falling || extras.isStill != isStill || size == .zero {
            (falling, isStill) = (mode, extras.isStill)
            startFalling()
        }
        drift(frame, isStill: extras.isStill)
    }

    /// Forgets that anything was moving, so the next frame sets it going again.
    func restart() {
        for layer in [late, cloud, glow] { layer.removeAllAnimations() }
        falling = nil
    }

    /// Streaks carry the light of the sky behind them.
    private static func lit(_ frame: SkyFrame) -> Float {
        let ground = frame.shade.range(in: CGRect(x: 0.2, y: 0.62, width: 0.6, height: 0.16))
        return min(0.40 + sqrt(ground.upperBound), 1)
    }

    private func quietly(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    // MARK: Night

    private func showMoon(_ moment: SkyMoment, _ extras: Extras) {
        // By day the moon is still there, pale and easily missed, as it is outside.
        let night = ramp(6, -8, moment.sun.height)
        let side: CGFloat = 38, place = Outlook.place(moment.moon), at = CGPoint(x: CGFloat(place.x) * size.width, y: CGFloat(place.y) * size.height)
        let words = CGRect(x: 0, y: extras.words.minY * size.height, width: extras.words.maxX * size.width, height: extras.words.height * size.height)
        let gap = hypot(max(words.minX - at.x, 0, at.x - words.maxX), max(words.minY - at.y, 0, at.y - words.maxY))
        moon.opacity = ramp(-1, 3, moment.moon.height) * (1 - moment.cover) * (0.16 + 0.84 * night) * (0.12 + 0.88 * ramp(12, 40, Float(gap)))
        guard moon.opacity > 0 else { return }
        if abs(extras.moonPhase - moonPhase) > 0.004 {
            moonPhase = extras.moonPhase
            moon.contents = Pictures.moon(side: 160, phase: Float(moonPhase))
        }
        moon.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        moon.position = at
        moon.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(moment.moon.across) * 0.5))
    }

    private func showStars(_ moment: SkyMoment, turn: Double) {
        // The last stars go as the sun comes within six degrees; a bright moon washes out the faint ones.
        let dark = ramp(-6, -15, moment.sun.height), moonlight = moment.moonlit * ramp(0, 20, moment.moon.height)
        stars.opacity = dark * (1 - moment.cover) * (1 - moment.fog * 0.8) * (0.95 - 0.35 * moonlight)
        guard stars.opacity > 0 else { return }
        if stars.contents == nil { stars.contents = Pictures.stars(side: 1400) }
        stars.setAffineTransform(CGAffineTransform(rotationAngle: turn * .pi / 180))
        let side = stars.bounds.height
        starMask.bounds = CGRect(x: 0, y: 0, width: side * 1.5, height: side * 1.5)
        starMask.position = CGPoint(x: side / 2, y: side / 2)
        starMask.colors = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)]
        // The mask turns the other way, so the stars fade above the horizon wherever they have got to.
        starMask.setAffineTransform(CGAffineTransform(rotationAngle: -turn * .pi / 180))
        let horizon = CGFloat(Outlook.horizon) * size.height, middle = stars.position.y, tall = side * 1.5
        starMask.startPoint = CGPoint(x: 0.5, y: 0.5 + (horizon - size.height * 0.36 - middle) / tall)
        starMask.endPoint = CGPoint(x: 0.5, y: 0.5 + (horizon - size.height * 0.02 - middle) / tall)
    }

    private func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    // MARK: Things that never stop

    /// The cloud fades to a slightly later self and back over a minute and a half, and sways by a few points.
    private func drift(_ frame: SkyFrame, isStill: Bool) {
        let isStorm = frame.glow != nil
        guard !isStill else {
            for layer in [late, cloud, glow] { layer.removeAllAnimations() }
            quietly { glow.opacity = 0 }
            return
        }
        if frame.later == nil {
            late.removeAnimation(forKey: "drift")
        } else if late.animation(forKey: "drift") == nil {
            late.add(loop("opacity", from: 0, to: 1, over: 44), forKey: "drift")
        }
        if cloud.animation(forKey: "sway") == nil {
            cloud.add(loop("transform.translation.x", from: -5, to: 5, over: 58), forKey: "sway")
        }
        if !isStorm {
            glow.removeAnimation(forKey: "storm")
        } else if glow.animation(forKey: "storm") == nil {
            // Far-off lightning, slow enough that nothing ever flashes: each swell takes over a second to come up.
            let swell = CAKeyframeAnimation(keyPath: "opacity")
            swell.values = [0.06, 0.10, 0.85, 0.30, 0.10, 0.08, 0.55, 0.12, 0.06]
            swell.keyTimes = [0, 0.18, 0.32, 0.42, 0.55, 0.70, 0.82, 0.94, 1]
            swell.calculationMode = .cubic
            swell.duration = 11
            swell.repeatCount = .infinity
            glow.add(swell, forKey: "storm")
        }
    }

    private func loop(_ key: String, from: Double, to: Double, over seconds: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = seconds
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    /// Two sheets of streaks at different distances, each a picture that repeats, sliding down by exactly one repeat.
    private func startFalling() {
        for (layer, isNear) in [(far, false), (near, true)] {
            layer.removeAllAnimations()
            layer.sublayers = nil
            guard let falling, size.width > 0, let tile = Self.tile(falling, isNear: isNear) else { continue }
            let tall = size.width * CGFloat(tile.height) / CGFloat(tile.width), count = Int((size.height / tall).rounded(.up)) + 1
            quietly {
                layer.frame = CGRect(x: 0, y: -tall, width: size.width, height: tall * CGFloat(count))
                layer.opacity = isNear ? 1 : 0.75
                layer.sublayers = (0..<count).map { row in
                    let copy = CALayer()
                    copy.contents = tile
                    copy.frame = CGRect(x: 0, y: CGFloat(row) * tall, width: size.width, height: tall)
                    return copy
                }
            }
            guard !isStill else { continue }
            let slide = CABasicAnimation(keyPath: "transform.translation.y")
            slide.fromValue = 0
            slide.toValue = tall
            slide.duration = falling == .rain ? (isNear ? 0.95 : 1.5) : (isNear ? 11 : 17)
            slide.repeatCount = .infinity
            layer.add(slide, forKey: "fall")
        }
    }

    private static var tiles: [String: CGImage] = [:]

    private static func tile(_ fall: Fall, isNear: Bool) -> CGImage? {
        let key = "\(fall)-\(isNear)"
        if let tile = tiles[key] { return tile }
        let tile = switch (fall, isNear) {
        case (.rain, false): Pictures.rain(width: 786, height: 1420, drops: 1500, long: 40...95, seed: 21)
        case (.rain, true): Pictures.rain(width: 786, height: 1420, drops: 460, long: 80...190, seed: 34)
        case (.snow, false): Pictures.snow(width: 786, height: 1420, flakes: 1100, size: 1.2...2.6, seed: 55)
        case (.snow, true): Pictures.snow(width: 786, height: 1420, flakes: 260, size: 2.2...7.5, seed: 89)
        }
        tiles[key] = tile
        return tile
    }
}
