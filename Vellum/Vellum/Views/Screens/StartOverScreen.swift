import SwiftUI

/// Asks once before a damaged journal is left behind for a new one. The safe answer is the bright one.
struct StartOverScreen: View {
    /// Returns false if it couldn't be done, which keeps the question open.
    let startOver: () async -> Bool
    let close: () -> Void

    @State private var hasFailed = false
    @State private var isWorking = false
    /// The second tap of a double tap on the way here must not count as an answer.
    @State private var isSettled = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                IconButton(glyph: .down, label: "Close", action: close)
                Spacer()
            }
            .padding(.horizontal, Space.regular)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            ViewThatFits(in: .vertical) {
                message.frame(maxHeight: .infinity)
                ScrollView { message.padding(.vertical, Space.wide) }
            }
            .allowsHitTesting(isSettled)
        }
        .background { AuraView(blend: MoodBlend(.calm), presence: 0.85) }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .task {
            try? await Task.sleep(for: .milliseconds(420))
            isSettled = true
        }
    }

    private var message: StateMessage {
        StateMessage(
            poise: .waiting, sky: MoodBlend(.calm), title: "Start a new journal?",
            message: hasFailed
                ? "That didn’t work. The old file is where it was, and nothing has been changed."
                : "Vellum will open with no pages. The old file is kept on this phone, but its pages won’t be shown.",
            actionTitle: "Not now", action: close, otherTitle: "Start a new journal", otherAction: begin
        )
    }

    private func begin() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            hasFailed = await !startOver()
            isWorking = false
            if !hasFailed { close() }
        }
    }
}

#Preview("Question") { StartOverScreen(startOver: { true }, close: {}) }
#Preview("Fails") { StartOverScreen(startOver: { false }, close: {}) }
