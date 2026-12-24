import SwiftUI

/// Asks once before a library that can't be read is put aside for a new one.
struct StartOverSheet: View {
    /// False if it could not be done.
    var begin: () async -> Bool
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Start a new library?", onDismissed: onDismissed) { Question(begin: begin) }
    }

    private struct Question: View {
        var begin: () async -> Bool
        @State private var isWorking = false
        @State private var hasFailed = false
        @Environment(\.palette) private var palette
        @Environment(\.dismissSheet) private var dismiss

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                RecordMascot(mood: hasFailed ? .warped : .sleeved, size: 148).padding(.leading, -8).padding(.bottom, 6)
                Text(hasFailed ? "The damaged file couldn't be moved, so nothing has changed. The phone may be out of space."
                     : "Every record stays on the shelf. Your mixes, your queue and your listening start empty. The damaged file is kept on this phone, beside the new one.")
                    .type(.body).foregroundStyle(palette.quiet).lineSpacing(3)
                PrimaryButton(title: hasFailed ? "Try again" : "Start a new library", action: start).disabled(isWorking).opacity(isWorking ? 0.4 : 1).padding(.top, 14)
                WordButton(title: "Not now") { dismiss() }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func start() {
            isWorking = true
            Task {
                let isDone = await begin()
                (isWorking, hasFailed) = (false, !isDone)
                if isDone { dismiss() } else { AccessibilityNotification.Announcement("The damaged file couldn't be moved. Nothing has changed.").post() }
            }
        }
    }
}

#if DEBUG
#Preview("Start over, dark") { PreviewStage("-state damaged -sheet startover", scheme: .dark) }
#Preview("Start over, light") { PreviewStage("-state damaged -sheet startover", scheme: .light) }
#Preview("Damaged, dark") { PreviewStage("-state damaged", scheme: .dark) }
#Preview("Damaged, light") { PreviewStage("-state damaged", scheme: .light) }
#endif
