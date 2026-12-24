import SwiftUI

/// A short note along the bottom, sometimes with a way back.
struct Toast: View {
    let message: String
    var actionTitle: String?
    var action: () -> Void = {}
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(message)
                .type(.label)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let actionTitle {
                Button(actionTitle) {
                    action()
                    dismiss()
                }
                .type(.label)
                .underline()
                .buttonStyle(.plain)
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .foregroundStyle(.ground)
        .background(.type)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .contain)
        .task(id: message) {
            AccessibilityNotification.Announcement(message).post()
            // Long enough to read and to reach for Undo.
            try? await Task.sleep(for: .seconds(actionTitle == nil ? 3.5 : 6))
            if !Task.isCancelled { dismiss() }
        }
    }
}

#Preview("Toast") {
    VStack { Spacer(); Toast(message: "Morning mug removed.", actionTitle: "Undo") {} }.background(.ground)
}
