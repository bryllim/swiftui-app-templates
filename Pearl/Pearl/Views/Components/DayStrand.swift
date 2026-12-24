import SwiftUI

/// A month as a thread, with a pearl wherever something was bought. Wider pearls cost more.
struct DayStrand: View {
    let month: MonthKey
    let today: Day
    let entries: [TransactionItem]
    @Environment(\.colorScheme) private var scheme

    private static let largest: CGFloat = 34
    private static let height: CGFloat = 44

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let reached = CGFloat(today.day) / CGFloat(month.dayCount) * width
                ZStack {
                    thread(reached: reached, width: width)
                    ForEach(days, id: \.day) { day in
                        PearlMark(.bright, size: size(day.spent)).position(x: place(day.day, in: width), y: Self.height / 2)
                    }
                }
            }
            .frame(height: Self.height)
            HStack {
                Text(verbatim: "1")
                Spacer()
                Text(verbatim: String(month.dayCount))
            }
            .typeStyle(.small, maximumScale: 1.5)
            .foregroundStyle(Palette.inkSoft)
        }
        .accessibilityHidden(true)
    }

    private func thread(reached: CGFloat, width: CGFloat) -> some View {
        Rectangle()
            .fill(LinearGradient(
                stops: [
                    .init(color: Palette.ink.faded(0.3).color(scheme), location: 0),
                    .init(color: Palette.ink.faded(0.5).color(scheme), location: reached / max(width, 1)),
                    .init(color: Palette.ink.faded(0.12).color(scheme), location: min(reached / max(width, 1) + 0.02, 1))
                ],
                startPoint: .leading, endPoint: .trailing
            ))
            .frame(height: 1)
    }

    private var days: [(day: Day, spent: Money)] {
        Dictionary(grouping: entries, by: \.transaction.day)
            .map { ($0.key, $0.value.total(\.transaction.spending)) }
            .filter { $0.1 > .zero }
            .sorted { $0.0 < $1.0 }
    }

    private func size(_ spent: Money) -> CGFloat {
        let highest = days.map(\.spent).max() ?? .zero
        return max(Self.largest * CGFloat(spent.fraction(of: highest)).squareRoot(), 8).rounded()
    }

    /// Kept far enough in that the first and last pearls are whole.
    private func place(_ day: Day, in width: CGFloat) -> CGFloat {
        let inset = Self.largest / 2
        return inset + (width - 2 * inset) * CGFloat(day.day - 1) / CGFloat(max(month.dayCount - 1, 1))
    }
}

#Preview("Strand") {
    let ledger = SeedLedger.make(today: Day(2026, 5, 24))
    let groceries = ledger.transactions(in: MonthKey(year: 2026, month: 5)).filter { $0.categoryID == Category.groceries.id }
    DayStrand(month: MonthKey(year: 2026, month: 5), today: Day(2026, 5, 24), entries: TransactionItem.items(groceries, in: ledger))
        .padding(Space.edge)
        .background(Palette.sheet)
}
