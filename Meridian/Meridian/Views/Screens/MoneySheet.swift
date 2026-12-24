import SwiftUI

/// What the trip has cost, day by day.
struct MoneySheet: View {
    @State private var model: MoneyViewModel
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize

    init(model: MoneyViewModel, root: RootViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.root, self.onClose) = (root, onClose)
    }

    var body: some View {
        BottomSheet(title: "Money", onDismissed: onClose) {
            SheetStage(model: model, emptyTitle: "Nothing spent yet", emptyMessage: "Note down what you pay for, in any currency, and see what each day came to.", height: 420) { bones } page: { page($0) }
        } footer: {
            if canAdd {
                VStack(spacing: 0) {
                    Button("Add an expense") { root.show(.expense(nil)) }.buttonStyle(PrimaryButtonStyle())
                    QuietButton(title: "Convert money") { root.show(.converter) }
                }
            }
        }
        .task { await model.observe() }
    }

    private var canAdd: Bool {
        switch model.state {
        case .loaded, .empty: true
        case .loading, .failed: false
        }
    }

    private func page(_ content: MoneyContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(content.total).textStyle(.display).foregroundStyle(palette.text.color).lineLimit(1).minimumScaleFactor(0.4)
                .padding(.top, -10).padding(.bottom, -8).padding(.leading, -3)
                .accessibilityLabel("\(content.total) spent in \(content.trip)")
            Text(content.detail).textStyle(.body).foregroundStyle(palette.textQuiet.color)
            SpendRuler(days: content.days, chosen: model.chosen) { model.choose($0) }.padding(.top, Metrics.large).padding(.horizontal, -Metrics.margin)
            ForEach(model.sections) { section in
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    Text(section.title).textStyle(.heading).foregroundStyle(palette.text.color).frame(maxWidth: .infinity, alignment: .leading)
                    Text(section.total).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .padding(.top, Metrics.large).padding(.bottom, Metrics.hair)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ForEach(section.rows) { row($0) }
            }
        }
        .animation(environment.motion(Motion.settle), value: model.chosen)
    }

    private func row(_ expense: ExpenseRow) -> some View {
        Button { root.show(.expense(expense.id)) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(expense.title).textStyle(.body).foregroundStyle(palette.text.color).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(expense.amount).textStyle(.body).foregroundStyle(palette.text.color)
                    if let converted = expense.converted { Text(converted).textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
                }
            }
            .padding(.vertical, 9)
            .frame(minHeight: 50)
            .hairline()
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var bones: some View {
        VStack(alignment: .leading, spacing: 0) {
            SkeletonBar("£203.05", .display)
            SkeletonBar("£50.76 on each day you spent", .body)
            ForEach(["Tiles and a long lunch", "Palace entry", "Tram and metro"], id: \.self) { SkeletonBar($0, .body).frame(minHeight: 50) }.padding(.top, 60)
        }
    }
}

/// The days of the trip as a ruler, with what was spent on each standing on it.
private struct SpendRuler: View {
    var days: [SpendDay]
    var chosen: Day?
    var onChoose: (Day) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @ScaledMetric(relativeTo: .caption2) private var width: CGFloat = 47

    private static var tallest: CGFloat { 84 }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(days) { day in
                    Button {
                        haptics?.tick()
                        onChoose(day.day)
                    } label: { column(day) }
                        .buttonStyle(PressStyle())
                        .disabled(day.amount.minorUnits == 0)
                        .accessibilityLabel(day.spoken)
                        .accessibilityAddTraits(day.day == chosen ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, Metrics.margin - 8)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func column(_ day: SpendDay) -> some View {
        let isUp = chosen == nil || chosen == day.day
        return VStack(spacing: 0) {
            // Each bar is turned metal, lit from the upper left like everything else.
            UnevenRoundedRectangle(topLeadingRadius: 2, topTrailingRadius: 2)
                .fill(LinearGradient(colors: [palette.barLight.color, palette.barMiddle.color, palette.barShade.color], startPoint: .leading, endPoint: .trailing))
                .frame(width: 15, height: max(Self.tallest * day.share, day.amount.minorUnits > 0 ? 3 : 0))
                .frame(height: Self.tallest, alignment: .bottom)
            Rectangle().fill(palette.outline.color).frame(height: 1)
            Text(day.weekday).textStyle(.small).foregroundStyle(palette.textQuiet.color).padding(.top, 6)
            Text(day.number).textStyle(.bodyStrong).foregroundStyle(palette.text.color)
        }
        .opacity(isUp ? 1 : 0.55)
        .frame(width: min(width, 84))
    }
}

#if DEBUG
#Preview("Money, dark") { PreviewStage(.now, sheets: [.money], trip: SampleTrips.lisbonID) }
#Preview("Money, light") { PreviewStage(.now, sheets: [.money], trip: SampleTrips.lisbonID, scheme: .light) }
#Preview("Money, loading, dark") { PreviewStage(.now, .loading, sheets: [.money]) }
#Preview("Money, loading, light") { PreviewStage(.now, .loading, sheets: [.money], scheme: .light) }
#Preview("Money, error, dark") { PreviewStage(.now, .error, sheets: [.money]) }
#Preview("Money, error, light") { PreviewStage(.now, .error, sheets: [.money], scheme: .light) }
#Preview("Money, nothing spent, dark") { PreviewStage(.now, sheets: [.money]) }
#Preview("Money, nothing spent, light") { PreviewStage(.now, sheets: [.money], scheme: .light) }
#endif
