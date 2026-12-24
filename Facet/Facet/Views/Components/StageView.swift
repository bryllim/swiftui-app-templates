import Lapidary
import SwiftUI
import UIKit

/// Shows the layers a moving stone is drawn to. SwiftUI has no view of its own for a Metal layer.
struct StageView: UIViewRepresentable {
    let stage: Stage
    /// Width of the stone's picture as a share of the whole.
    let share: CGFloat

    func makeUIView(context: Context) -> Holder { Holder() }
    func updateUIView(_ view: Holder, context: Context) { view.hold(stage, share: share) }

    final class Holder: UIView {
        private var stage: Stage?
        private var share: CGFloat = 1

        func hold(_ stage: Stage, share: CGFloat) {
            self.share = share
            guard stage !== self.stage else { return }
            layer.sublayers?.forEach { $0.removeFromSuperlayer() }
            self.stage = stage
            isUserInteractionEnabled = false
            layer.addSublayer(stage.cast)
            layer.addSublayer(stage.stone)
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            stage?.cast.frame = bounds
            stage?.stone.frame = bounds.insetBy(dx: bounds.width * (1 - share) / 2, dy: bounds.height * (1 - share) / 2)
            CATransaction.commit()
        }
    }
}
