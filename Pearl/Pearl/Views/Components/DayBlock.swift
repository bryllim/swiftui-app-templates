import SwiftUI

/// Room for the dates down the left of the page, page edge included.
enum DayGutter {
    static let width: CGFloat = 84
}

/// One day's entries with its date beside them. The date holds at the top of the page while the day
/// goes by, then is carried off by the last of its rows.
struct DayBlock<Rows: View>: View {
    let group: ActivitySnapshot.DayGroup
    let today: Day
    @ViewBuilder let rows: Rows
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var height: CGFloat = 0

    var body: some View {
        if typeSize.isAccessibilitySize {
            // No room for a margin at this size, so the date goes above.
            VStack(alignment: .leading, spacing: 0) {
                Text(group.day.relativeName(to: today))
                    .typeStyle(.heading)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Space.edge)
                    .padding(.top, 26)
                rows
            }
        } else {
            VStack(spacing: 0) { rows }
                .frame(maxWidth: .infinity, minHeight: 62, alignment: .top)
                .padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                // Behind the rows, which never enter its column, and so read before them.
                .background(alignment: .topLeading) { date }
                .accessibilityElement(children: .contain)
        }
    }

    private var date: some View {
        let room = height
        return VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: String(group.day.day))
                .font(FontBook.font(FontCut(size: 26, weight: 430)))
                .foregroundStyle(Palette.ink)
            Text(name).typeStyle(.small, maximumScale: 1.3).foregroundStyle(Palette.inkSoft)
        }
        .fixedSize()
        .padding(.leading, Space.edge)
        .padding(.top, 7)
        .padding(.bottom, 10)
        .visualEffect { view, proxy in
            let place = proxy.bounds(of: .scrollView)?.minY ?? 0
            // Held clear of the clock, and never past the end of its own day.
            return view.offset(y: min(max(place + 8, 0), max(room - proxy.size.height, 0)))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(.isHeader)
    }

    private var name: String {
        group.day == today ? "Today" : group.day.formatted(.dateTime.weekday(.abbreviated))
    }
}

#Preview("Day") {
    let ledger = SeedLedger.make(today: Day(2026, 5, 20))
    let items = Array(TransactionItem.items(ledger.transactions, in: ledger).prefix(4))
    DayBlock(group: .init(day: Day(2026, 5, 20), items: items, spent: Money(1_615)), today: Day(2026, 5, 20)) {
        ForEach(items) { TransactionRow(item: $0, money: MoneyFormat(currency: .usd)).padding(.leading, DayGutter.width) }
    }
    .padding(.trailing, Space.edge)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
