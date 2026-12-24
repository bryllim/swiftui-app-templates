import SwiftUI

/// The month's plan as one sum. The two figures that can be changed are typed into the sum itself, and
/// what they leave for a day answers above as they change.
struct PlanSheet: View {
    @State var model: PlanEditorViewModel
    let onClose: () -> Void
    let onSaved: () -> Void

    @State private var refusals = 0
    @State private var width: CGFloat = 320
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        EditorFrame(
            form: .plan,
            title: model.state.value.map { "Plan for \($0.month.name)" } ?? "This month's plan",
            state: model.state, saveFailed: model.saveFailed, onClose: onClose, retry: model.load
        ) { context in
            outcome(context)
            VStack(spacing: 0) {
                line(.income, title: "Comes in, after tax", entry: model.income)
                RowRule(inset: 0)
                line(.setAside, title: "Kept for savings", entry: model.setAside)
                RowRule(inset: 0)
                bills(context)
            }
            .padding(.top, 16)
            currencies.padding(.top, 4)
        } footer: { _ in
            EntryFooter(
                currency: model.currency, title: "Save", canSave: model.canSave,
                press: { model.press($0) },
                onRefused: { refusals += 1 },
                save: { if await model.save() { onSaved() } }
            )
        }
        .task { await model.load() }
    }

    // MARK: What it comes to

    private func outcome(_ context: PlanEditorContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let even = model.evenDay {
                Text(even.isNegative ? "Short by, each day" : "For each day").typeStyle(.label, maximumScale: 1.5).foregroundStyle(Palette.inkSoft)
                FigureText(money: even.magnitude, format: model.money, width: width, size: 64, isOver: even.isNegative).padding(.top, 12)
                // At the largest text sizes this would push the row being typed out of sight.
                if !typeSize.isAccessibilitySize {
                    Text(even.isNegative ? "Savings and bills come to more than comes in." : "To spend, once savings and bills are covered.")
                        .typeStyle(.body)
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                }
            } else {
                Text(model.changesCurrency ? "Now in \(model.currency.code)" : "Start with what comes in").typeStyle(.title)
                Text(model.changesCurrency
                    ? "Amounts keep their figures and change their label. Nothing is converted."
                    : "Your usual monthly take-home. If more arrives, it counts as soon as you add it.")
                    .typeStyle(.body)
                    .foregroundStyle(Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .padding(.top, 6)
        .motion(.count, value: model.evenDay)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .accessibilityElement(children: .combine)
    }

    // MARK: The sum

    private func line(_ field: PlanEditorViewModel.Field, title: String, entry: AmountEntry) -> some View {
        let isActive = model.field == field
        return Button { model.field = field } label: {
            HStack(spacing: 12) {
                Text(title).typeStyle(.label, maximumScale: 1.5).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                EntryAmount(
                    entry: entry, format: model.money, size: 24, alignment: .trailing, isActive: isActive, refusals: isActive ? refusals : 0
                )
            }
            .foregroundStyle(isActive ? Palette.ink : Palette.inkSoft)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .motion(.touch, value: isActive)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(model.money.string(entry.total))
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private func bills(_ context: PlanEditorContext) -> some View {
        if context.bills > .zero, !model.changesCurrency {
            HStack(spacing: 12) {
                Text("Bills").typeStyle(.label, maximumScale: 1.5)
                Spacer()
                Text(verbatim: model.money.string(context.bills)).typeStyle(.amount, maximumScale: 1.5)
            }
            .foregroundStyle(Palette.inkSoft)
            .frame(minHeight: 50)
            .accessibilityElement(children: .combine)
            RowRule(inset: 0)
        }
    }

    // MARK: Currency

    private var currencies: some View {
        ScrollView(.horizontal) {
            ChoiceRow(
                options: Currency.offered,
                selection: Binding(get: { model.currency }, set: { model.choose($0) }),
                title: \.code,
                label: "Currency"
            )
            .padding(.horizontal, Space.edge)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.edge)
    }
}

#if DEBUG
private struct PlanPreview: View {
    let state: DemoState

    var body: some View {
        PlanSheet(
            model: PlanEditorViewModel(repository: state.repository(), clock: .fixed(DemoState.day)),
            onClose: {}, onSaved: {}
        )
        .background(Palette.ground)
    }
}

#Preview("Loaded") { PlanPreview(state: .loaded) }
#Preview("Loading") { PlanPreview(state: .loading) }
#Preview("Empty: nothing set yet") { PlanPreview(state: .empty) }
#Preview("Failed") { PlanPreview(state: .failed) }
#endif
