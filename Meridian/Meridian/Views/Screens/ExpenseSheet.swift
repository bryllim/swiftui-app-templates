import SwiftUI

/// Something paid for.
struct ExpenseSheet: View {
    @State private var model: ExpenseFormModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: ExpenseFormModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
    }

    var body: some View {
        FormSheet(model: model, title: model.isNew ? "Add an expense" : "Edit expense", saveTitle: model.isNew ? "Add" : "Save", choosing: choosing, height: 230, onClose: onClose) {
            if model.isChoosingCurrency {
                CurrencyList(chosen: model.currency) { code in
                    model.currency = code
                    model.isChoosingCurrency = false
                }
            } else {
                fields
            }
        }
    }

    private var choosing: (title: String, back: () -> Void)? {
        model.isChoosingCurrency ? ("Paid in", { model.isChoosingCurrency = false }) : nil
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            AmountField(label: "Amount", amount: $model.amount, currency: model.currency) { model.isChoosingCurrency = true }
            FieldRow(title: "What for", text: $model.title, prompt: "Lunch")
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Day").textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Wording.shortDate(model.day)).textStyle(.heading).foregroundStyle(palette.text.color)
                }
                .accessibilityHidden(true)
                DayRulerField(title: "Day", day: model.day) { model.day = $0 }
            }
            .padding(.top, 18)
            if !model.isNew { FormDelete(title: "Delete", question: "Tap again to delete it", delete: model.delete) }
        }
    }
}

/// A sum typed large, with its currency beside it as a button.
struct AmountField: View {
    var label: String
    @Binding var amount: String
    var currency: String
    var onCurrency: () -> Void

    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 60

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            TextField(label, text: $amount, prompt: Text("0").foregroundStyle(palette.textQuiet.color))
                .textFieldStyle(.plain)
                .font(Font(Typeface.medium.font(size: min(size, 84))))
                .tracking(-2)
                .minimumScaleFactor(0.4)
                .foregroundStyle(palette.text.color)
                .tint(palette.text.color)
                .entry(.amount)
                .accessibilityLabel(label)
            CurrencyButton(code: currency, action: onCurrency)
        }
        .hairline()
    }
}

struct CurrencyButton: View {
    var code: String
    var action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(code).textStyle(.title).foregroundStyle(palette.text.color)
                IconView(.down, size: 16).foregroundStyle(palette.outline.color).padding(.top, 5)
            }
            .fixedSize()
            .frame(minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Currency, \(Currency.find(code)?.name ?? code)")
    }
}

#if DEBUG
#Preview("Edit expense, dark") { PreviewStage(.now, sheets: [.expense(SampleTrips.expenseID)], trip: SampleTrips.lisbonID) }
#Preview("Edit expense, light") { PreviewStage(.now, sheets: [.expense(SampleTrips.expenseID)], trip: SampleTrips.lisbonID, scheme: .light) }
#Preview("Edit expense, loading, dark") { PreviewStage(.now, .loading, sheets: [.expense(SampleTrips.expenseID)]) }
#Preview("Edit expense, loading, light") { PreviewStage(.now, .loading, sheets: [.expense(SampleTrips.expenseID)], scheme: .light) }
#Preview("Edit expense, error, dark") { PreviewStage(.now, .error, sheets: [.expense(SampleTrips.expenseID)]) }
#Preview("Edit expense, error, light") { PreviewStage(.now, .error, sheets: [.expense(SampleTrips.expenseID)], scheme: .light) }
#Preview("New expense, dark") { PreviewStage(.now, sheets: [.expense(nil)]) }
#Preview("New expense, light") { PreviewStage(.now, sheets: [.expense(nil)], scheme: .light) }
#endif
