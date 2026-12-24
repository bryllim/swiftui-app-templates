import SwiftUI

/// One currency in another, at sample rates that say so.
struct ConverterSheet: View {
    @State private var model: ConverterModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics

    init(model: ConverterModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
    }

    var body: some View {
        BottomSheet(title: title, isTall: model.choosing != nil, onBack: model.choosing == nil ? nil : { model.choosing = nil }, onDismissed: onClose) {
            SheetStage(model: model, height: 480) { bones } page: { _ in
                if let side = model.choosing {
                    CurrencyList(chosen: side == .from ? model.from : model.to) { model.choose($0) }
                } else {
                    page
                }
            }
        }
        .task { await model.loadOnce() }
    }

    private var title: String {
        switch model.choosing {
        case .from: "Convert from"
        case .to: "Convert to"
        case nil: "Convert"
        }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            AmountField(label: "Amount", amount: $model.amount, currency: model.from) { model.choosing = .from }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(model.result).textStyle(.display).foregroundStyle(palette.text.color).lineLimit(1).minimumScaleFactor(0.35)
                    .padding(.leading, -3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CurrencyButton(code: model.to) { model.choosing = .to }
            }
            .padding(.top, -6)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Sample rate, not a live one").textStyle(.bodyStrong).foregroundStyle(palette.text.color)
                    Text(model.rate).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                Spacer(minLength: 0)
                IconButton(icon: .swap, label: "Swap the two") {
                    haptics?.click()
                    model.swap()
                }
                .padding(.trailing, -10)
            }
            VStack(spacing: 0) {
                ForEach(model.table, id: \.from) { line in
                    HStack {
                        Text(line.from).foregroundStyle(palette.textQuiet.color)
                        Spacer(minLength: 12)
                        Text(line.to).foregroundStyle(palette.text.color)
                    }
                    .textStyle(.body)
                    .frame(minHeight: 44)
                    .hairline()
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, Metrics.medium)
        }
    }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("5000", .display)
            SkeletonBar("£26.38", .display)
            SkeletonBar("Sample rate, not a live one", .body)
        }
    }
}

#if DEBUG
#Preview("Converter, dark") { PreviewStage(.now, sheets: [.converter]) }
#Preview("Converter, light") { PreviewStage(.now, sheets: [.converter], scheme: .light) }
#Preview("Converter, loading, dark") { PreviewStage(.now, .loading, sheets: [.converter]) }
#Preview("Converter, loading, light") { PreviewStage(.now, .loading, sheets: [.converter], scheme: .light) }
#Preview("Converter, error, dark") { PreviewStage(.now, .error, sheets: [.converter]) }
#Preview("Converter, error, light") { PreviewStage(.now, .error, sheets: [.converter], scheme: .light) }
#endif
