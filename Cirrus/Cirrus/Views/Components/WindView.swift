import SwiftUI

/// Puts the wind's layers on screen. SwiftUI has no view whose animations run without the app.
struct WindView: UIViewRepresentable {
    var wind: WindLayers.Wind

    func makeUIView(context: Context) -> Field { Field() }
    func updateUIView(_ field: Field, context: Context) { field.layers.show(wind) }

    final class Field: UIView {
        let layers = WindLayers()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            layer.addSublayer(layers.root)
            NotificationCenter.default.addObserver(self, selector: #selector(wake), name: UIApplication.willEnterForegroundNotification, object: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func wake() { layers.restart() }

        /// Endless animations also stop when a view is taken off the screen and put back, as scrolling lists do.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { layers.restart() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            layers.resize(to: bounds.size)
        }
    }
}
