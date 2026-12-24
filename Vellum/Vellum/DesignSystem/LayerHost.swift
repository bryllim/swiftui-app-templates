import SwiftUI
import UIKit

/// A few Core Animation layers that know how to lay themselves out and how to keep moving on their own.
///
/// SwiftUI animates by running view code on every frame. Movement that never ends is handed to Core Animation
/// instead, which carries it out in another process, so an app standing idle does no work at all.
@MainActor
protocol LayerScene: AnyObject {
    init()
    var root: CALayer { get }
    func layOut(in size: CGSize)
    /// Starts or stops whatever goes on by itself. Called again whenever the layers come back on screen,
    /// because Core Animation drops running animations when they leave it.
    func move(_ isMoving: Bool)
}

/// Puts a `LayerScene` into a SwiftUI hierarchy. SwiftUI has no way to own a layer.
struct LayerHost<Scene: LayerScene>: UIViewRepresentable {
    var isMoving: Bool
    let update: (Scene) -> Void

    func makeUIView(context: Context) -> LayerView<Scene> { LayerView() }

    func updateUIView(_ view: LayerView<Scene>, context: Context) {
        update(view.scene)
        view.isMoving = isMoving
    }
}

final class LayerView<Scene: LayerScene>: UIView {
    let scene = Scene()
    var isMoving = false { didSet { if isMoving != oldValue { scene.move(isMoving && window != nil) } } }

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        layer.addSublayer(scene.root)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scene.root.frame = bounds
        scene.layOut(in: bounds.size)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        scene.move(isMoving && window != nil)
    }
}
