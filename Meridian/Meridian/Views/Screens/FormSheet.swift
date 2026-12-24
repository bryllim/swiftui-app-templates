import SwiftUI

/// The frame every form shares: its states, what went wrong, and the one button that keeps it.
struct FormSheet<Model: FormModel, Fields: View>: View {
    let model: Model
    var title: String
    var saveTitle: String
    /// Set while something is being chosen inside the form: what it is, and how to go back.
    var choosing: (title: String, back: () -> Void)?
    /// About how tall the form is, for while it is being read.
    var height: CGFloat = 0
    var onClose: () -> Void
    @ViewBuilder var fields: Fields

    var body: some View {
        BottomSheet(title: choosing?.title ?? title, isTall: choosing != nil, onBack: choosing?.back, onDismissed: onClose) {
            SheetStage(model: model, height: height) { FormBones(height: height) } page: { _ in fields }
        } footer: {
            if model.state.value != nil, choosing == nil { SaveButton(model: model, title: saveTitle) }
        }
        .task { await model.loadOnce() }
    }
}

private struct SaveButton<Model: FormModel>: View {
    let model: Model
    var title: String

    @Environment(\.dismissSheet) private var dismiss
    @Environment(\.haptics) private var haptics

    var body: some View {
        Button(title) {
            Task {
                guard await model.save() else { return }
                haptics?.click()
                dismiss()
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!model.canSave)
        .padding(.vertical, Metrics.small)
    }
}

/// Runs a deletion, then closes the sheet if it worked.
struct FormDelete: View {
    var title: String
    var question: String
    var delete: () async -> Bool

    @Environment(\.dismissSheet) private var dismiss

    var body: some View {
        DeleteButton(title: title, question: question) { Task { if await delete() { dismiss() } } }.padding(.top, Metrics.small)
    }
}

/// As many rows as the form is tall, so that the sheet does not open on empty space.
private struct FormBones: View {
    var height: CGFloat

    private static let row: CGFloat = 50
    private static let lines = ["Name of the thing", "Somewhere", "Another place", "When it is"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<max(Int(height / Self.row), 1), id: \.self) { index in
                HStack(spacing: 24) {
                    SkeletonBar("Label it", .body)
                    SkeletonBar(Self.lines[index % Self.lines.count], .body)
                }
                .frame(minHeight: Self.row)
            }
        }
    }
}

#if DEBUG
#Preview("A form, loading, dark") { PreviewStage(.now, .loading, sheets: [.itemForm(nil, on: nil)]) }
#Preview("A form, loading, light") { PreviewStage(.now, .loading, sheets: [.itemForm(nil, on: nil)], scheme: .light) }
#Preview("A form, error, dark") { PreviewStage(.now, .error, sheets: [.itemForm(nil, on: nil)]) }
#Preview("A form, error, light") { PreviewStage(.now, .error, sheets: [.itemForm(nil, on: nil)], scheme: .light) }
#endif
