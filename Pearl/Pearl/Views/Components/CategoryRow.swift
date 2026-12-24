import SwiftUI

/// A category: its icon, its name, what is left, and a hairline lit for as much as is left.
struct CategoryRow: View {
    let status: CategoryStatus
    let money: MoneyFormat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                Icon(symbol: status.category.symbol).foregroundStyle(Palette.ink)
                layout {
                    Text(status.category.name).typeStyle(.label).frame(maxWidth: .infinity, alignment: .leading)
                    CategoryAmount(status: status, money: money)
                }
            }
            LightRule(share: status.limit > .zero ? 1 - status.fill : 0, isOver: status.isOver)
        }
        .padding(.top, 18)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The same category beside the ring, where what went out matters as much as what is left.
struct CategoryLine: View {
    let status: CategoryStatus
    let money: MoneyFormat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        HStack(alignment: .top, spacing: 16) {
            Icon(symbol: status.category.symbol)
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(status.category.name).typeStyle(.label)
                    Text(spending).typeStyle(.caption).foregroundStyle(Palette.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                CategoryAmount(status: status, money: money)
            }
        }
        .padding(.vertical, Space.row)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var spending: String {
        if status.spent.isNegative { return "\(money.string(status.spent.magnitude)) came back" }
        return status.limit > .zero
            ? "\(money.string(status.spent)) of \(money.string(status.limit))"
            : "No limit"
    }
}

private struct CategoryAmount: View {
    let status: CategoryStatus
    let money: MoneyFormat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(verbatim: money.string(status.limit > .zero ? status.left.magnitude : status.spent.magnitude))
                .typeStyle(.amount)
                .foregroundStyle(status.isOver ? Palette.over : Palette.ink)
            Text(word).typeStyle(.caption).foregroundStyle(Palette.inkSoft)
        }
    }

    private var word: String {
        guard status.limit > .zero else { return status.spent.isNegative ? "back" : "spent" }
        return status.isOver ? "over" : "left"
    }
}

/// A two-point rule across the row. The lit part is money still there, brightest at its end.
struct LightRule: View {
    /// 0 to 1.
    let share: Double
    var isOver = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * min(max(share, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(isOver ? Palette.over.faded(0.85) : Palette.hairline)
                if !isOver, width > 0 {
                    Capsule().fill(light).frame(width: max(width, 2))
                }
            }
        }
        .frame(height: 2)
        .motion(.draw, value: share)
        .accessibilityHidden(true)
    }

    private var light: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: Palette.ink.faded(0.26).color(scheme), location: 0),
                .init(color: Palette.ink.faded(0.4).color(scheme), location: 0.5),
                .init(color: Palette.rose.color(scheme), location: 0.8),
                .init(color: Palette.blue.color(scheme), location: 0.93),
                .init(color: Palette.ink.color(scheme), location: 1)
            ],
            startPoint: .leading, endPoint: .trailing
        )
    }
}

#Preview("Categories") {
    let today = Day(2026, 5, 24)
    let rows = CategoryStatus.all(in: SeedLedger.make(today: today), month: today.monthKey)
    ScrollView {
        ForEach(rows) { CategoryRow(status: $0, money: MoneyFormat(currency: .usd)) }
    }
    .padding(.horizontal, Space.edge)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
