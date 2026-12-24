import SwiftUI

/// Asks before something that cannot be undone. The safe answer is the bright one.
struct ConfirmSheet: View {
    var title: String
    var message: String
    var confirmTitle: String
    var cancelTitle: String
    /// Returns false if it failed, which keeps the sheet open.
    var onConfirm: () async -> Bool
    var onDismissed: () -> Void

    @State private var hasFailed = false

    var body: some View {
        BottomSheet(title: title, onDismissed: onDismissed) {
            ConfirmBody(message: hasFailed ? "That didn't go through. Everything is still here." : message,
                        confirmTitle: confirmTitle, cancelTitle: cancelTitle) {
                let isDone = await onConfirm()
                hasFailed = !isDone
                return isDone
            }
        }
    }
}

private struct ConfirmBody: View {
    var message: String
    var confirmTitle: String
    var cancelTitle: String
    var onConfirm: () async -> Bool

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismissSheet

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.large) {
            Text(message).textStyle(.body).foregroundStyle(palette.textQuiet.color)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: Metrics.hair) {
                Button(cancelTitle, action: dismissSheet).buttonStyle(PrimaryButtonStyle())
                Button(confirmTitle) {
                    Task { if await onConfirm() { dismissSheet() } }
                }
                .buttonStyle(TextButtonStyle())
            }
        }
        .padding(.top, Metrics.small)
    }
}

#Preview("Confirm") {
    ConfirmSheet(title: "Delete this habit?", message: "Stretch and its 67 recorded days will be deleted.",
                 confirmTitle: "Delete", cancelTitle: "Keep it", onConfirm: { true }, onDismissed: {})
}
