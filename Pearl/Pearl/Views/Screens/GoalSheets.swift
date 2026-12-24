import SwiftUI

/// Names a goal and says how much it takes.
struct GoalSheet: View {
    @State var model: GoalEditorViewModel
    let onClose: () -> Void
    let onSaved: () -> Void

    @FocusState private var isNaming: Bool
    @State private var refusals = 0

    var body: some View {
        EditorFrame(
            form: .goal, isNew: !model.isEditing,
            title: model.isEditing ? "Edit goal" : "New goal",
            state: model.state, saveFailed: model.saveFailed, onClose: onClose, retry: model.load
        ) { context in
            InputField(prompt: "What it's for", text: $model.name, icon: .goal, isFocused: $isNaming)
            EntryAmount(entry: model.entry, format: context.money, isActive: !isNaming, refusals: refusals)
                .contentShape(Rectangle())
                .onTapGesture { isNaming = false }
                .sheetGap(34)
            Text(context.saved > .zero ? "\(context.money.string(context.saved)) saved so far." : "How much it takes altogether.")
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .padding(.top, 16)
                .padding(.bottom, 18)
            if model.isEditing {
                ConfirmButton(
                    title: "Remove goal",
                    question: "The goal and its \(context.money.string(context.saved)) are removed from Pearl. Your actual money stays where it is.",
                    confirm: "Remove goal",
                    action: { if await model.delete() { onSaved() } }
                )
            }
        } footer: { context in
            if !isNaming {
                EntryFooter(
                    currency: context.money.currency, title: model.isEditing ? "Save" : "Start goal", canSave: model.canSave,
                    press: { model.entry.press($0) },
                    onRefused: { refusals += 1 },
                    save: { if await model.save() { onSaved() } }
                )
            }
        }
        .task { await model.load() }
    }
}

#if DEBUG
private struct GoalPreview: View {
    let state: DemoState
    var id: UUID?

    var body: some View {
        GoalSheet(model: GoalEditorViewModel(repository: state.repository(), editing: id), onClose: {}, onSaved: {})
            .background(Palette.ground)
    }
}

#Preview("Loaded") { GoalPreview(state: .loaded) }
#Preview("Loading") { GoalPreview(state: .loading) }
#Preview("Empty: goal was removed") { GoalPreview(state: .empty, id: UUID()) }
#Preview("Failed") { GoalPreview(state: .failed) }
#endif
