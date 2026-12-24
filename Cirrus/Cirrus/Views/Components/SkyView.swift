import SkyEngine
import SwiftUI

/// Puts the window's layers on screen. SwiftUI has no view whose animations run without the app.
struct SkyView: UIViewRepresentable {
    var frame: SkyFrame?
    var extras: SkyLayers.Extras
    /// How far what hangs in the sky has been moved from its usual place, in points.
    var hang: CGFloat = 0
    /// Goes up by one each time the cloud is touched.
    var touches = 0

    func makeUIView(context: Context) -> Pane { Pane() }

    func updateUIView(_ pane: Pane, context: Context) {
        if let frame { pane.show(frame, extras) }
        pane.hang(by: hang)
        pane.touch(touches)
    }

    final class Pane: UIView {
        private let layers = SkyLayers()
        private var last: (SkyFrame, SkyLayers.Extras)?
        private var hung: CGFloat = 0
        private var touched = 0

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            layer.addSublayer(layers.root)
            // Core Animation drops endless animations when the app leaves the screen; the next frame starts them again.
            NotificationCenter.default.addObserver(self, selector: #selector(wake), name: UIApplication.willEnterForegroundNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        func show(_ frame: SkyFrame, _ extras: SkyLayers.Extras) {
            // Scrolling asks many times a second with nothing new to show.
            if let last, last.0.sky === frame.sky, last.1 == extras { return }
            last = (frame, extras)
            layers.show(frame, extras)
        }

        func hang(by distance: CGFloat) {
            hung = distance
            layers.hang(by: distance)
        }

        func touch(_ count: Int) {
            if count > touched { layers.touch() }
            touched = count
        }

        @objc private func wake() {
            layers.restart()
            if let last { layers.show(last.0, last.1) }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            layers.resize(to: bounds.size)
            if let last { layers.show(last.0, last.1) }
            layers.hang(by: hung)
        }
    }
}
