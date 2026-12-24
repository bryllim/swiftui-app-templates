import SwiftUI

/// Asks once before a damaged file is put aside. Nothing is deleted.
struct StartOverSheet: View {
    /// Says whether it worked.
    var confirm: () async -> Bool
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Start with no places?", onDismissed: onDismissed) { Question(confirm: confirm) }
    }

    /// Apart from the sheet, so that it can ask the sheet to close.
    private struct Question: View {
        var confirm: () async -> Bool

        @State private var isWorking = false
        @State private var hasFailed = false
        @Environment(\.dismissSheet) private var dismissSheet
        @Environment(\.haptics) private var haptics

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                CloudMark(mood: .gathering, width: 180).frame(maxWidth: .infinity).padding(.bottom, 8)
                Text("The damaged file is kept on this phone under another name, but the places in it will not be shown.").typeStyle(.body)
                if hasFailed { Text("That did not work, so nothing has changed. The phone may be out of space.").typeStyle(.body) }
                VStack(spacing: 4) {
                    PrimaryButton(title: "Start with no places", action: begin)
                    QuietButton(title: "Not now") { dismissSheet() }
                }
                .padding(.top, 14)
                .disabled(isWorking)
            }
            .fixedSize(horizontal: false, vertical: true)
        }

        private func begin() {
            isWorking = true
            Task {
                let worked = await confirm()
                (isWorking, hasFailed) = (false, !worked)
                if worked { haptics?.settle() } else { haptics?.refused() }
                if worked { dismissSheet() }
            }
        }
    }
}

#if DEBUG
#Preview("Start over") { PreviewStage(.damaged, screen: .startOver) }
#Preview("Start over, light") { PreviewStage(.damaged, screen: .startOver, scheme: .light) }
#endif
