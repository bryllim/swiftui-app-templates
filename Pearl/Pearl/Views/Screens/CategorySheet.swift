import SwiftUI

/// A category. It opens to be read: what is left, and the month as a thread with a pearl for each
/// purchase. Changing the limit, the name or the icon happens in the same sheet.
struct CategorySheet: View {
    @State var model: CategoryEditorViewModel
    let onClose: () -> Void
    let onSaved: () -> Void
    let onOpenEntry: (UUID) -> Void

    @FocusState private var isNaming: Bool
    @State private var refusals = 0
    @State private var width: CGFloat = 320

    var body: some View {
        EditorFrame(
            form: .category, isNew: !model.isEditing,
            title: title, state: model.state, saveFailed: model.saveFailed, onClose: onClose, retry: model.load
        ) { context in
            ZStack(alignment: .topLeading) {
                if model.isChanging {
                    form(context).transition(.blurred)
                } else {
                    reading(context).transition(.blurred)
                }
            }
            .motion(.surface, value: model.isChanging)
        } footer: { context in
            if model.isChanging {
                if !isNaming {
                    EntryFooter(
                        currency: context.money.currency, title: "Save", canSave: model.canSave,
                        press: { model.entry.press($0) },
                        onRefused: { refusals += 1 },
                        save: { if await model.save() { onSaved() } }
                    )
                }
            } else {
                Button(context.limit > .zero ? "Change limit" : "Set a limit") { model.isChanging = true }
                    .buttonStyle(ActionStyle(fillsWidth: true))
                    .padding(.horizontal, Space.edge)
                    .padding(.top, 14)
            }
        }
        .task { await model.load() }
    }

    private var title: String {
        guard model.isEditing else { return "New category" }
        return model.isChanging || model.name.isEmpty ? "Category" : model.name
    }

    // MARK: Reading

    private func reading(_ context: CategoryEditorContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(lead(context)).typeStyle(.label).foregroundStyle(Palette.inkSoft).padding(.top, 18)
            FigureText(
                money: (context.limit > .zero ? context.left : context.spent).magnitude,
                format: context.money, width: width, isOver: context.isOver
            )
            .padding(.top, 14)
            Text(comparison(context))
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            DayStrand(month: context.month, today: context.today, entries: context.entries).padding(.top, 34)
            if context.entries.isEmpty {
                StateMessage(title: "Nothing spent here yet", message: "Choose this category when you add an entry, and it will show up here.")
                    .padding(.top, 40)
            } else {
                entries(context).padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private func lead(_ context: CategoryEditorContext) -> String {
        guard context.limit > .zero else { return context.spent.isNegative ? "Came back in \(context.month.name)" : "Spent in \(context.month.name)" }
        return context.isOver ? "Over in \(context.month.name)" : "Left in \(context.month.name)"
    }

    private func comparison(_ context: CategoryEditorContext) -> String {
        let money = context.money
        let last = context.spentLastMonth > .zero
            ? "\(context.month.adding(months: -1).name) came to \(money.string(context.spentLastMonth))."
            : "Nothing went out of it last month."
        guard context.limit > .zero else { return "It has no limit.\n\(last)" }
        return "\(money.string(max(context.spent, .zero))) of \(money.string(context.limit)) spent.\n\(last)"
    }

    private func entries(_ context: CategoryEditorContext) -> some View {
        VStack(spacing: 0) {
            ForEach(context.entries) { item in
                Button { onOpenEntry(item.id) } label: { DatedRow(item: item, today: context.today, money: context.money) }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Opens the entry")
                if item.id != context.entries.last?.id { RowRule(inset: 0) }
            }
        }
    }

    // MARK: Changing

    private func form(_ context: CategoryEditorContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            InputField(prompt: "Name", text: $model.name, icon: IconName(rawValue: model.symbol), isFocused: $isNaming)
            Text("Limit for \(context.month.name)")
                .typeStyle(.label)
                .foregroundStyle(Palette.inkSoft)
                .sheetGap(28)
            EntryAmount(entry: model.entry, format: context.money, isActive: !isNaming, refusals: refusals)
                .contentShape(Rectangle())
                .onTapGesture { isNaming = false }
                .padding(.top, 14)
            Text(guide(context))
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            SymbolPicker(selection: $model.symbol).padding(.top, 22)
            if model.canDelete {
                ConfirmButton(
                    title: "Remove category",
                    question: "What's in it moves to Everything else. Its limit is forgotten.",
                    confirm: "Remove category",
                    action: { if await model.delete() { onSaved() } }
                )
                .padding(.top, 10)
            }
        }
    }

    private func guide(_ context: CategoryEditorContext) -> String {
        guard model.isEditing else { return "Leave it at zero to just keep count." }
        return context.spentLastMonth > .zero
            ? "Last month came to \(context.money.string(context.spentLastMonth))."
            : "\(context.money.string(max(context.spent, .zero))) spent so far."
    }
}

/// An entry where the category is already known, so the date takes its place.
private struct DatedRow: View {
    let item: TransactionItem
    let today: Day
    let money: MoneyFormat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).typeStyle(.label).multilineTextAlignment(.leading)
                Text(item.transaction.day.relativeName(to: today)).typeStyle(.caption).foregroundStyle(Palette.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: item.transaction.kind == .expense ? money.string(item.transaction.amount) : money.signed(item.transaction.amount))
                .typeStyle(.amount)
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The icons a category can carry.
struct SymbolPicker: View {
    @Binding var selection: String

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Space.target), spacing: 4)], spacing: 4) {
            ForEach(IconName.categoryChoices, id: \.self) { icon in
                let isSelected = icon.rawValue == selection
                Button { selection = icon.rawValue } label: {
                    Icon(icon, maximumScale: 1.2)
                        .foregroundStyle(isSelected ? Palette.ink : Palette.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: Space.target)
                        .background { if isSelected { Circle().fill(Palette.lit).frame(width: 44, height: 44) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(icon.rawValue.capitalized) icon")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .sensoryFeedback(Haptic.tick, trigger: selection)
    }
}

#if DEBUG
private struct CategoryPreview: View {
    let state: DemoState
    var id: UUID? = Category.groceries.id

    var body: some View {
        CategorySheet(
            model: CategoryEditorViewModel(repository: state.repository(), clock: .fixed(DemoState.day), editing: id),
            onClose: {}, onSaved: {}, onOpenEntry: { _ in }
        )
        .background(Palette.ground)
    }
}

#Preview("Loaded") { CategoryPreview(state: .loaded) }
#Preview("New") { CategoryPreview(state: .loaded, id: nil) }
#Preview("Loading") { CategoryPreview(state: .loading) }
#Preview("Empty: category was removed") { CategoryPreview(state: .empty, id: UUID()) }
#Preview("Failed") { CategoryPreview(state: .failed) }
#endif
