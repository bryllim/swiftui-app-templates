import SwiftUI

/// A line at the foot of the screen after something is deleted, with the way back.
struct UndoNotice: View {
    let message: String
    let undo: (() -> Void)?
    @Shades private var shades

    var body: some View {
        HStack(spacing: Space.regular) {
            Text(message).typeset(.label)
            if let undo {
                Button(action: undo) {
                    HStack(spacing: 6) {
                        Icon(.undo, size: 20)
                        Text("Undo").typeset(.label)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FadeButtonStyle())
            }
        }
        .foregroundStyle(shades.onSolid)
        .padding(.horizontal, 22)
        .frame(minHeight: 48)
        .background(shades.solid, in: Capsule())
        .padding(.horizontal, Space.regular)
    }
}
