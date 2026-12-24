import SwiftUI
import UIKit

extension View {
    /// Colours the status bar to go with the sky, as the page reports it through `StatusInk`.
    ///
    /// Left to SwiftUI, the status bar follows the phone's light or dark setting, which knows nothing of the weather. Changing
    /// that setting for the whole app would also change the sheets and the keyboard, which should follow it. iOS asks the
    /// frontmost window, so a clear one that lets every touch through lies over the app and gives the answer.
    func coloursStatusBar() -> some View {
        backgroundPreferenceValue(StatusInk.self) { isLight in
            // Until anything has been said the launch colour is on screen, which is dark.
            StatusBarCover(isLight: isLight ?? true).accessibilityHidden(true)
        }
    }
}

private struct StatusBarCover: UIViewRepresentable {
    var isLight: Bool

    func makeUIView(context: Context) -> Anchor { Anchor() }
    func updateUIView(_ anchor: Anchor, context: Context) { anchor.controller.isLight = isLight }
    static func dismantleUIView(_ anchor: Anchor, coordinator: ()) { anchor.lift() }

    /// Sits in the page to learn which scene it is in, and keeps the cover there for as long as the page is.
    final class Anchor: UIView {
        let controller = StatusBarController()
        private var cover: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard cover?.windowScene !== window?.windowScene || cover == nil else { return }
            lift()
            guard let scene = window?.windowScene else { return }
            let cover = UIWindow(windowScene: scene)
            cover.windowLevel = .normal + 1
            cover.isUserInteractionEnabled = false
            cover.backgroundColor = .clear
            cover.accessibilityElementsHidden = true
            cover.rootViewController = controller
            cover.isHidden = false
            self.cover = cover
        }

        func lift() {
            cover?.isHidden = true
            cover?.rootViewController = nil
            cover = nil
        }
    }
}

private final class StatusBarController: UIViewController {
    var isLight = true {
        didSet {
            guard isLight != oldValue else { return }
            // As long as the words of the window take to turn.
            UIView.animate(withDuration: 0.35) { self.setNeedsStatusBarAppearanceUpdate() }
        }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { isLight ? .lightContent : .darkContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }
}
