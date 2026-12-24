import SwiftUI

/// Asks once before a logbook that cannot be read is put aside.
struct StartOverSheet: View {
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        BottomSheet(title: "Start with no trips?", onDismissed: onClose) {
            Text("The file that cannot be read stays on this phone under another name. Nothing in it is deleted. Meridian will not show those trips, and your settings go back to how they were at first.")
                .textStyle(.body).foregroundStyle(palette.textQuiet.color)
                .fixedSize(horizontal: false, vertical: true)
        } footer: {
            StartOverButtons(root: root)
        }
    }
}

private struct StartOverButtons: View {
    let root: RootViewModel

    @Environment(\.dismissSheet) private var dismiss
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: 0) {
            Button("Start with no trips") {
                isWorking = true
                Task {
                    let isDone = await root.startOver()
                    isWorking = false
                    if isDone { dismiss() }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isWorking)
            QuietButton(title: "Cancel") { dismiss() }
        }
    }
}

#if DEBUG
#Preview("Start over, dark") { PreviewStage(.now, .unreadable, sheets: [.startOver]) }
#Preview("Start over, light") { PreviewStage(.now, .unreadable, sheets: [.startOver], scheme: .light) }
#Preview("Start over, refused, dark") { PreviewStage(.now, .stuck, sheets: [.startOver]) }
#Preview("Start over, refused, light") { PreviewStage(.now, .stuck, sheets: [.startOver], scheme: .light) }
#Preview("Cannot be read, dark") { PreviewStage(.now, .unreadable) }
#Preview("Cannot be read, light") { PreviewStage(.now, .unreadable, scheme: .light) }
#endif
