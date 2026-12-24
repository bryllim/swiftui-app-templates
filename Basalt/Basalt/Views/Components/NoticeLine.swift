import SwiftUI

/// One line at the top for something that failed, or that can still be undone. It leaves by itself.
struct NoticeLine: View {
    var notice: NoticeViewModel.Notice
    var onUndo: () -> Void
    var onEnd: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    /// Long enough to read, and longer when there is something to decide.
    private var stay: Duration { .seconds(notice.before == nil ? 5 : isVoiceOverOn ? 20 : 8) }

    var body: some View {
        HStack(spacing: Metrics.medium) {
            Text(notice.text).textStyle(.bodyStrong).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if notice.before != nil {
                Button(action: onUndo) {
                    // Inside the button, or only the word itself could be pressed.
                    Text("Undo").textStyle(.bodyStrong).underline().frame(minWidth: Metrics.target, minHeight: Metrics.target)
                }
                .buttonStyle(PressStyle())
            }
        }
        .foregroundStyle(palette.onFill.color)
        .padding(.leading, 22)
        .padding(.trailing, notice.before == nil ? 22 : 12)
        .padding(.vertical, 8)
        // As wide as the page and as tall as its name, so it covers what is there instead of cutting it in two.
        .frame(maxWidth: .infinity, minHeight: 76)
        .background { RoundedRectangle(cornerRadius: 32, style: .continuous).fill(palette.fill.color).shadow(color: palette.shadow.color, radius: 9, x: 6, y: 6) }
        .padding(.horizontal, Metrics.margin - 10)
        .onTapGesture(perform: onEnd)
        .task(id: notice.id) {
            if notice.before == nil { haptics?.refused() }
            AccessibilityNotification.Announcement(notice.text).post()
            try? await Task.sleep(for: stay)
            guard !Task.isCancelled else { return }
            onEnd()
        }
    }
}
