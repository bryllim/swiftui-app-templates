import SwiftUI

/// Asked once, before a damaged garden is put to one side and an empty one is begun.
struct StartOverSheet: View {
    var model: FocusViewModel
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Start a new garden?", onDismissed: onDismissed) {
            StartOverWords()
        } footer: {
            StartOverFooter { await model.startOver() }
        }
    }
}

private struct StartOverWords: View {
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: Metrics.large) {
            StoneView(mood: .cracked, radius: 40, hasShadow: true).padding(.top, Metrics.small)
            Text("The damaged file stays on this phone under another name. The new garden starts empty.")
                .textStyle(.body).foregroundStyle(palette.textQuiet.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StartOverFooter: View {
    var action: () async -> Bool

    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetFooter(title: "Start a new garden", action: action)
            Button("Not now") { dismiss() }.buttonStyle(TextButtonStyle()).padding(.bottom, Metrics.small)
        }
        .frame(maxWidth: .infinity)
    }
}

#if DEBUG
#Preview("Start over, dark") { PreviewStage(.damaged, arguments: ["-screen", "startover"]) { RootView(app: $0) } }
#Preview("Start over, light") { PreviewStage(.damaged, scheme: .light, arguments: ["-screen", "startover"]) { RootView(app: $0) } }
#endif
