import SwiftUI

/// Add or edit an entry. The figure has the sheet to itself; what it was and when sit in one quiet
/// group above the keys.
struct TransactionSheet: View {
    @State var model: TransactionEditorViewModel
    let onClose: () -> Void
    let onSaved: () -> Void
    let onDeleted: (Transaction) -> Void

    @FocusState private var isWritingNote: Bool
    @State private var isPickingDate = false
    @State private var refusals = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        EditorFrame(
            form: .entry, isNew: !model.isEditing,
            title: model.isEditing ? "Edit entry" : "New entry",
            state: model.state, saveFailed: model.saveFailed, onClose: onClose, retry: model.load
        ) { context in
            fields(context)
        } footer: { context in
            footer(context)
        }
        .task { await model.load() }
    }

    // MARK: Fields

    @ViewBuilder
    private func fields(_ context: TransactionEditorContext) -> some View {
        if model.isBillPayment {
            Text("Bill payment").typeStyle(.label).foregroundStyle(Palette.inkSoft).frame(minHeight: Space.target)
        } else {
            ChoiceRow(options: Transaction.Kind.allCases, selection: $model.kind, title: \.title)
        }
        EntryAmount(
            entry: model.entry, format: context.money, isActive: !isWritingNote && !isPickingDate,
            refusals: refusals, onAdd: { model.entry.press(.plus) }
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: showPad)
        .sheetGap(38)
        // At the largest text sizes the category comes straight after the amount, clear of the keys.
        if !typeSize.isAccessibilitySize {
            underAmount(context)
                .frame(maxWidth: .infinity, minHeight: Space.target, alignment: .leading)
                .padding(.top, 10)
        }
        VStack(alignment: .leading, spacing: 0) {
            if model.kind != .income, !model.isBillPayment {
                CategoryPicker(categories: context.categories, selection: $model.categoryID)
                    .padding(.horizontal, -Space.edge)
                    .transition(.blurred)
            }
            HStack(spacing: 20) {
                InputField(prompt: "Note", text: $model.note, isFocused: $isWritingNote)
                dateButton
            }
        }
        .motion(.touch, value: model.kind)
        .sheetGap(typeSize.isAccessibilitySize ? 12 : 26)
        if typeSize.isAccessibilitySize { underAmount(context).padding(.top, 14) }
        if model.isEditing {
            Button { Task { if let removed = await model.delete() { onDeleted(removed) } } } label: {
                HStack(spacing: 8) {
                    Icon(.trash, size: 20)
                    Text("Delete entry")
                }
            }
            .buttonStyle(.plainAction)
            .foregroundStyle(Palette.inkSoft)
            .padding(.leading, -4)
            .padding(.top, 6)
        }
    }

    /// Usual purchases until something is typed, then what saving would leave for today.
    private func underAmount(_ context: TransactionEditorContext) -> some View {
        ZStack(alignment: .leading) {
            if let forecast = model.forecast {
                Text(verbatim: forecast.sentence(context.money))
                    .typeStyle(.body)
                    .foregroundStyle(forecast.isOver ? Palette.over : Palette.inkSoft)
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.blurred)
            } else if model.entry.isZero, !context.repeats.isEmpty, !typeSize.isAccessibilitySize {
                repeats(context).transition(.blurred)
            }
        }
        .motion(.count, value: model.forecast)
    }

    private func repeats(_ context: TransactionEditorContext) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 24) {
                ForEach(context.repeats) { item in
                    Button { model.use(item) } label: {
                        HStack(spacing: 8) {
                            Text(verbatim: item.note).typeStyle(.body)
                            Text(verbatim: context.money.string(item.amount)).typeStyle(.body).foregroundStyle(Palette.inkSoft)
                        }
                        .frame(minHeight: Space.target)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Again: \(item.note), \(context.money.string(item.amount))")
                }
            }
            .padding(.horizontal, Space.edge)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.edge)
    }

    private var dateButton: some View {
        Button {
            isWritingNote = false
            isPickingDate.toggle()
        } label: {
            Text(model.day.relativeName(to: model.today))
                .typeStyle(.label)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isPickingDate ? Palette.ink : Palette.inkSoft)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Date")
        .accessibilityValue(model.day.relativeName(to: model.today))
    }

    // MARK: Footer

    /// The keyboard, the calendar and the pad share one space, one at a time.
    @ViewBuilder
    private func footer(_ context: TransactionEditorContext) -> some View {
        if isWritingNote {
            EmptyView()
        } else if isPickingDate {
            VStack(spacing: 14) {
                CalendarGrid(selection: $model.day, latest: model.today)
                Button("Use this date", action: showPad).buttonStyle(ActionStyle(fillsWidth: true))
            }
            .padding(.horizontal, Space.edge)
            .padding(.top, 8)
        } else {
            EntryFooter(
                currency: context.money.currency,
                title: model.isEditing ? "Save" : model.kind == .expense ? "Add" : "Add \(model.kind.title.lowercased())",
                canSave: model.canSave,
                press: { model.entry.press($0) },
                onRefused: { refusals += 1 },
                save: { if await model.save() { onSaved() } }
            )
        }
    }

    private func showPad() {
        isWritingNote = false
        isPickingDate = false
    }
}

extension Transaction.Kind {
    var title: String {
        switch self {
        case .expense: "Spent"
        case .refund: "Refund"
        case .income: "Income"
        }
    }
}

extension Transaction.Kind: Identifiable {
    var id: Self { self }
}

private extension SpendingForecast {
    /// Red is for the month running out, not for one day going past its share.
    var isOver: Bool {
        if case .monthOver = self { true } else { false }
    }

    func sentence(_ money: MoneyFormat) -> String {
        switch self {
        case .leavesToday(let amount): "Leaves \(money.string(amount)) for today"
        case .pastToday(let amount): "Goes \(money.string(amount)) past today's share"
        case .monthOver(let amount): "Puts the month \(money.string(amount)) over"
        }
    }
}

#if DEBUG
private struct TransactionPreview: View {
    let state: DemoState

    var body: some View {
        ZStack {
            SheetScrim {}
            TransactionSheet(
                model: TransactionEditorViewModel(repository: state.repository(), clock: .fixed(DemoState.day)),
                onClose: {}, onSaved: {}, onDeleted: { _ in }
            )
        }
        .background(Palette.ground)
    }
}

#Preview("Loaded") { TransactionPreview(state: .loaded) }
#Preview("Loading") { TransactionPreview(state: .loading) }
#Preview("Failed") { TransactionPreview(state: .failed) }
#Preview("Empty: entry was removed") {
    TransactionSheet(
        model: TransactionEditorViewModel(repository: DemoState.empty.repository(), clock: .fixed(DemoState.day), editing: UUID()),
        onClose: {}, onSaved: {}, onDeleted: { _ in }
    )
}
#endif
