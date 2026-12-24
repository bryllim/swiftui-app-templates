import SwiftUI

/// The sheet every form sits in. It draws the loading, gone and failed states,
/// so each form only describes its fields.
struct EditorFrame<Value: Sendable, Content: View, More: View, Footer: View>: View {
    let form: FormKind
    var isNew = false
    let title: String
    let state: LoadState<Value>
    var saveFailed = false
    var onEdit: (() -> Void)?
    let onClose: () -> Void
    let retry: () async -> Void
    @ViewBuilder let content: (Value) -> Content
    @ViewBuilder let more: (Value) -> More
    @ViewBuilder let footer: (Value) -> Footer

    var body: some View {
        BottomSheet(title: title, canExpand: More.self != EmptyView.self && state.value != nil, onEdit: state.value == nil ? nil : onEdit, onClose: onClose) {
            switch state {
            case .loading:
                FormSkeleton(form: form, isNew: isNew)
            case .empty:
                StateMessage(
                    mood: .lost,
                    title: form.goneTitle,
                    message: form.goneMessage,
                    actionTitle: "Close",
                    action: onClose
                )
                .padding(.vertical, 20)
            case .loaded(let value):
                VStack(alignment: .leading, spacing: 0) {
                    content(value)
                    if saveFailed {
                        Text("That didn't save. Everything you typed is still here, so try again.")
                            .typeStyle(.caption)
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.edge)
                .padding(.bottom, 10)
            case .failed:
                StateMessage(
                    mood: .lost,
                    title: form.failedTitle(isNew: isNew),
                    message: "Your ledger is safe on this phone. It just didn't open this time.",
                    actionTitle: "Try again",
                    action: { Task { await retry() } }
                )
                .padding(.vertical, 20)
            }
        } more: {
            if case .loaded(let value) = state {
                more(value)
            }
        } footer: {
            if case .loaded(let value) = state {
                footer(value).padding(.bottom, 8)
            }
        }
    }
}

extension EditorFrame where More == EmptyView {
    init(
        form: FormKind, isNew: Bool = false, title: String, state: LoadState<Value>, saveFailed: Bool, onClose: @escaping () -> Void,
        retry: @escaping () async -> Void,
        @ViewBuilder content: @escaping (Value) -> Content, @ViewBuilder footer: @escaping (Value) -> Footer
    ) {
        self.init(
            form: form, isNew: isNew, title: title, state: state, saveFailed: saveFailed, onEdit: nil, onClose: onClose, retry: retry,
            content: content, more: { _ in EmptyView() }, footer: footer
        )
    }
}

/// Asks once more, in place, before something that cannot be undone.
struct ConfirmButton: View {
    let title: String
    let question: String
    let confirm: String
    let action: () async -> Void
    @State private var isAsking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isAsking {
                Text(question).typeStyle(.body).foregroundStyle(Palette.inkSoft)
                HStack(spacing: 14) {
                    Button(confirm) { Task { await action() } }.buttonStyle(.primaryAction)
                    Button("Keep it") { isAsking = false }.buttonStyle(.plainAction)
                }
            } else {
                Button { isAsking = true } label: {
                    HStack(spacing: 8) {
                        Icon(.trash, size: 20)
                        Text(title)
                    }
                }
                .buttonStyle(.plainAction)
                .padding(.leading, -4)
            }
        }
        .motion(.touch, value: isAsking)
    }
}

#Preview("Save failed, delete asked") {
    EditorFrame(form: .entry, title: "Edit entry", state: LoadState.loaded("Coffee"), saveFailed: true, onClose: {}, retry: {}) { note in
        VStack(alignment: .leading, spacing: 20) {
            Text(note).typeStyle(.label)
            ConfirmButton(title: "Delete", question: "Delete this entry?", confirm: "Delete it") {}
        }
    } footer: { _ in
        Button("Save") {}.buttonStyle(.primaryAction).padding(.horizontal, Space.edge)
    }
    .background(Palette.ground)
}
