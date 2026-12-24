import SwiftUI

extension View {
    /// Shows what the board says over whatever sheet is open, and clear of its buttons: after a save that
    /// failed, the one to press next is among them.
    /// - Parameter foot: How much of the window's foot is taken when no sheet is.
    func notices(on board: NoticeBoard, foot: CGFloat) -> some View { modifier(NoticeHost(board: board, foot: foot)) }
}

/// A word about a change that failed or can be undone, said without taking the screen away. Leaves by itself.
///
/// It lies beside the sheets and not in one, so it outlives them. No sheet may call itself modal to
/// VoiceOver: that would hide this, and with it the only way to undo.
private struct NoticeHost: ViewModifier {
    let board: NoticeBoard
    var foot: CGFloat

    @State private var sheetFoot: CGFloat?
    @Environment(\.self) private var environment
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.accessibilityVoiceOverEnabled) private var isListenedTo

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let notice = board.notice {
                    row(notice)
                        .padding(.horizontal, Metrics.medium)
                        .padding(.bottom, Metrics.small + (sheetFoot ?? foot))
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: notice.id) {
                            AccessibilityNotification.Announcement(notice.text + (notice.canUndo ? ". You can undo this." : "")).post()
                            // Reaching it by ear takes longer than by eye.
                            try? await Task.sleep(for: .seconds(isListenedTo && notice.canUndo ? 30 : 5))
                            if !Task.isCancelled { board.dismiss() }
                        }
                }
            }
            .animation(environment.motion(Motion.settle), value: board.notice)
            .animation(environment.motion(Motion.settle), value: sheetFoot)
            .onPreferenceChange(SheetFoot.self) { foot in MainActor.assumeIsolated { sheetFoot = foot } }
            .onChange(of: board.notice) { _, new in
                if new?.kind == .failed { haptics?.refused() }
            }
    }

    private func row(_ notice: Notice) -> some View {
        HStack(spacing: 0) {
            Button { board.dismiss() } label: { label(notice) }
                .buttonStyle(PressStyle())
                .accessibilityHint("Dismisses this message")
            if notice.canUndo {
                Button { Task { await board.undo() } } label: {
                    Text("Undo").textStyle(.bodyStrong).foregroundStyle(palette.text.color).padding(.horizontal, 18).frame(minHeight: 56)
                }
                .buttonStyle(PressStyle())
            }
        }
        .background(palette.isDark ? Pigment(0x26282C).color : palette.raised.color, in: .rect(cornerRadius: 16))
        .shadow(color: .black.opacity(palette.isDark ? 0.5 : 0.14), radius: 24, y: 10)
    }

    private func label(_ notice: Notice) -> some View {
        HStack(spacing: 14) {
            GyroMark(notice.kind == .failed ? .lost : .aligned, diameter: 28)
            Text(notice.text).textStyle(.caption).foregroundStyle(palette.text.color).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.leading, 18)
        .padding(.trailing, notice.canUndo ? 0 : 18)
        .padding(.vertical, 14)
    }
}
