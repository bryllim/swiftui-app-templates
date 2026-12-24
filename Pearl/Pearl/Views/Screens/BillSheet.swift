import SwiftUI

/// A monthly bill: what it's called, how much, and the day it falls on, picked by sliding along the month.
struct BillSheet: View {
    @State var model: BillEditorViewModel
    let onClose: () -> Void
    let onSaved: () -> Void

    @FocusState private var isNaming: Bool
    @State private var refusals = 0

    var body: some View {
        EditorFrame(
            form: .bill, isNew: !model.isEditing,
            title: model.isEditing ? "Bill" : "New bill",
            state: model.state, saveFailed: model.saveFailed, onClose: onClose, retry: model.load
        ) { context in
            InputField(prompt: "Name, such as Rent", text: $model.name, icon: .bill, isFocused: $isNaming)
            EntryAmount(entry: model.entry, format: context.money, isActive: !isNaming, refusals: refusals)
                .contentShape(Rectangle())
                .onTapGesture { isNaming = false }
                .sheetGap(34)
            Text(due)
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .contentTransition(.numericText())
                .motion(.touch, value: model.dueDay)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            DayRuler(day: $model.dueDay).padding(.top, 10)
            SwitchRow(title: "Paid for \(context.month.name)", isOn: $model.isPaid).padding(.top, 14)
            if model.isEditing {
                ConfirmButton(
                    title: "Remove bill",
                    question: "It stops coming round each month. Payments already made stay in Activity.",
                    confirm: "Remove bill",
                    action: { if await model.delete() { onSaved() } }
                )
                .padding(.top, 4)
            }
        } footer: { context in
            if !isNaming {
                EntryFooter(
                    currency: context.money.currency, title: model.isEditing ? "Save" : "Add bill", canSave: model.canSave,
                    press: { model.entry.press($0) },
                    onRefused: { refusals += 1 },
                    save: { if await model.save() { onSaved() } }
                )
            }
        }
        .task { await model.load() }
    }

    private var due: String {
        let day = "Due on day \(model.dueDay) of each month."
        return model.isDueDayClamped ? "\(day) This month that is day \(model.dueDate.day)." : day
    }
}

#if DEBUG
private struct BillPreview: View {
    let state: DemoState
    var id: UUID?

    var body: some View {
        BillSheet(
            model: BillEditorViewModel(repository: state.repository(), clock: .fixed(DemoState.day), editing: id),
            onClose: {}, onSaved: {}
        )
        .background(Palette.ground)
    }
}

#Preview("Loaded") { BillPreview(state: .loaded) }
#Preview("Loading") { BillPreview(state: .loading) }
#Preview("Empty: bill was removed") { BillPreview(state: .empty, id: UUID()) }
#Preview("Failed") { BillPreview(state: .failed) }
#endif
