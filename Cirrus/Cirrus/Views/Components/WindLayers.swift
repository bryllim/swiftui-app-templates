import QuartzCore

/// Wind as fine hairs, all bending the same way round. Light runs along them, faster in a stronger wind.
///
/// The hairs are one drawing that never changes. What moves is a sheet of soft light and dark used as a mask over a
/// brighter copy of them, slid by the system's renderer, so the app does nothing while the wind blows.
@MainActor
final class WindLayers {
    let root = CALayer()
    private let field = CALayer(), quiet = CAShapeLayer(), bright = CAShapeLayer(), sheet = CALayer()
    private var size = CGSize.zero
    private var shown: Wind?

    struct Wind: Equatable {
        /// Metres a second.
        var speed: Double
        /// Degrees it blows from.
        var from: Double
        var isStill: Bool
    }

    init() {
        root.masksToBounds = true
        root.addSublayer(field)
        field.addSublayer(quiet)
        field.addSublayer(bright)
        bright.mask = sheet
        for hairs in [quiet, bright] {
            hairs.fillColor = nil
            hairs.strokeColor = CGColor(gray: 1, alpha: 1)
            hairs.lineCap = .round
        }
        quiet.lineWidth = 0.7
        quiet.opacity = 0.24
        bright.lineWidth = 1.1
    }

    func resize(to size: CGSize) {
        guard size != self.size, size.width > 0 else { return }
        self.size = size
        if let shown { draw(shown) }
    }

    func show(_ wind: Wind) {
        guard wind != shown else { return }
        shown = wind
        if size.width > 0 { draw(wind) }
    }

    /// Core Animation drops endless animations when the app leaves the screen.
    func restart() { if let shown, size.width > 0 { draw(shown) } }

    private func draw(_ wind: Wind) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.frame = CGRect(origin: .zero, size: size)
        // Drawn blowing to the right on a square big enough to cover the view whichever way it is turned.
        let side = hypot(size.width, size.height) + 40
        field.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        field.position = CGPoint(x: size.width / 2, y: size.height / 2)
        // North is up. Wind from the west blows to the right.
        field.setAffineTransform(CGAffineTransform(rotationAngle: (wind.from + 90) * .pi / 180))
        let hairs = Self.hairs(side: side, count: 74 + Int(min(wind.speed, 20) * 2))
        for layer in [quiet, bright] {
            layer.frame = field.bounds
            layer.path = hairs
        }
        slide(wind, side: side)
        CATransaction.commit()
    }

    private func slide(_ wind: Wind, side: CGFloat) {
        sheet.removeAllAnimations()
        sheet.sublayers = nil
        let wide: CGFloat = 340
        sheet.frame = CGRect(x: -wide, y: 0, width: side + wide * 2, height: side)
        // Each band of the sheet carries its own gusts, out of step with its neighbours.
        let bands = 46, high = side / CGFloat(bands)
        for band in 0..<bands {
            for copy in 0..<Int((side / wide).rounded(.up)) + 2 {
                let gust = CAGradientLayer(), shift = wide * CGFloat((Double(band) * 0.618034).truncatingRemainder(dividingBy: 1))
                gust.frame = CGRect(x: CGFloat(copy) * wide - shift, y: CGFloat(band) * high, width: wide, height: high)
                gust.startPoint = CGPoint(x: 0, y: 0.5)
                gust.endPoint = CGPoint(x: 1, y: 0.5)
                // Rises slowly and ends sooner, so it can be seen which way it is going.
                gust.locations = [0, 0.12, 0.52, 0.60, 1]
                gust.colors = [0, 0, 0.95, 0, 0].map { CGColor(gray: 0, alpha: $0) }
                sheet.addSublayer(gust)
            }
        }
        guard !wind.isStill, wind.speed > 0.2 else { return }
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = 0
        slide.toValue = wide
        slide.duration = max(26 / (1.6 + wind.speed), 1.1)
        slide.repeatCount = .infinity
        sheet.add(slide, forKey: "wind")
    }

    /// Long level strokes that bend together, as grass does.
    private static func hairs(side: CGFloat, count: Int) -> CGPath {
        let path = CGMutablePath()
        // A sequence that never clumps: each value lands in the widest gap the earlier ones left.
        func spread(_ i: Int, _ step: Double) -> CGFloat { CGFloat((Double(i) * step + 0.37).truncatingRemainder(dividingBy: 1)) }
        for i in 0..<count {
            let y = spread(i, 0.618034) * side, start = spread(i, 0.754878) * side * 0.95 - side * 0.12, long = side * (0.16 + 0.34 * spread(i, 0.569840))
            for step in 0...24 {
                let x = start + long * CGFloat(step) / 24
                let bend = sin(Double(x / side) * 5.2 + Double(y / side) * 1.8) * 13 + sin(Double(x / side) * 11 + Double(y / side) * 4) * 3
                let point = CGPoint(x: x, y: y + bend)
                step == 0 ? path.move(to: point) : path.addLine(to: point)
            }
        }
        return path
    }
}
