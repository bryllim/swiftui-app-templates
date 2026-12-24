import SwiftUI

/// The one question before a library that cannot be read is put aside.
struct StartOverSheet: View {
    @State var model: StartOverViewModel
    /// Called when there is a library to go on with.
    var onStarted: () -> Void
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Start with no decks?", onDismissed: onDismissed) {
            StartOverQuestion(problem: model.problem)
        } footer: {
            StartOverAnswer(model: model, onStarted: onStarted)
        }
    }
}

private struct StartOverQuestion: View {
    var problem: LoadFailure?

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            StoneView(look: .mascot(.split), diameter: 150).frame(maxWidth: .infinity).padding(.vertical, Metrics.medium)
            Text("The damaged file is not deleted. It stays on this phone under another name, in case it can be repaired.")
                .textStyle(.body).foregroundStyle(palette.textQuiet.color).fixedSize(horizontal: false, vertical: true)
            ProblemLine(problem: problem)
        }
    }
}

private struct StartOverAnswer: View {
    let model: StartOverViewModel
    var onStarted: () -> Void

    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        VStack(spacing: 6) {
            Button("Start with no decks") {
                Task {
                    guard await model.startOver() else { return }
                    onStarted()
                    dismiss()
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("Not now", action: dismiss).buttonStyle(TextButtonStyle())
        }
        .padding(.bottom, Metrics.small)
    }
}

#if DEBUG
#Preview("Asked") { PreviewStage(.damaged) { app in StartOverSheet(model: app.startOver(), onStarted: {}, onDismissed: {}) } }
#Preview("Asked, light") { PreviewStage(.damaged, scheme: .light) { app in StartOverSheet(model: app.startOver(), onStarted: {}, onDismissed: {}) } }
#endif
