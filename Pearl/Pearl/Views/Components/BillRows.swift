import SwiftUI

extension BillStatus {
    /// When it is due, or when it was paid.
    var timing: String {
        if let payment { return "Paid \(payment.day.formatted(.dateTime.day().month(.abbreviated)))" }
        let date = dueDay.formatted(.dateTime.weekday(.wide).day())
        switch daysAway {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case ..<0: return "Was due \(date)"
        default: return date
        }
    }
}

/// Bills to come on one thin line through time. The next one is lit.
struct BillTimeline: View {
    let bills: [BillStatus]
    let money: MoneyFormat
    let open: (BillStatus) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(bills) { status in
                Button { open(status) } label: {
                    BillLine(status: status, money: money) {
                        bead(isFirst: status.id == bills.first?.id, isLast: status.id == bills.last?.id)
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens the bill")
            }
        }
    }

    private func bead(isFirst: Bool, isLast: Bool) -> some View {
        VStack(spacing: 6) {
            Group {
                if isFirst {
                    PearlMark(.bright, size: 12)
                } else {
                    Circle().strokeBorder(Palette.inkFaint, lineWidth: 1.5)
                }
            }
            .frame(width: 11, height: 11)
            if !isLast {
                Rectangle().fill(Palette.hairline).frame(width: 1).frame(maxHeight: .infinity)
            }
        }
        // Set level with the name beside it, and running on to the next bead.
        .padding(.top, 20)
        .padding(.bottom, -14)
        .frame(width: 24)
    }
}

/// A bill, when it is due and what it costs, with something at its front to mark it.
struct BillLine<Mark: View>: View {
    let status: BillStatus
    let money: MoneyFormat
    @ViewBuilder let mark: Mark
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        HStack(alignment: .top, spacing: 16) {
            mark
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    Text(status.bill.name).typeStyle(.label)
                    Text(status.timing).typeStyle(.caption).foregroundStyle(Palette.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: money.string(status.amount)).typeStyle(.amount)
            }
            .padding(.vertical, 14)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A bill with a mark to press once it is paid.
struct BillRow: View {
    let status: BillStatus
    let money: MoneyFormat
    /// Nil in past months, where payments are history.
    let onTogglePaid: (() -> Void)?
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onEdit) {
                BillLine(status: status, money: money) { Icon(.bill).padding(.top, 14) }
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Opens the bill")
            if let onTogglePaid {
                Button(action: onTogglePaid) {
                    ZStack {
                        Circle().strokeBorder(Palette.inkFaint, lineWidth: 1.5)
                        Circle().fill(Palette.ink)
                            .overlay { Icon(.check, size: 16, maximumScale: 1).foregroundStyle(Palette.onInk) }
                            .opacity(status.isPaid ? 1 : 0)
                    }
                    .frame(width: 26, height: 26)
                    .frame(width: Space.target, height: Space.target)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .motion(.touch, value: status.isPaid)
                .sensoryFeedback(Haptic.key, trigger: status.isPaid)
                .accessibilityLabel(status.isPaid ? "Mark \(status.bill.name) as not paid" : "Mark \(status.bill.name) as paid")
                .padding(.trailing, -9)
            }
        }
    }
}

#Preview("Bills") {
    let today = Day(2026, 5, 24)
    let bills = BillStatus.all(in: SeedLedger.make(today: today), month: today.monthKey, today: today)
    let money = MoneyFormat(currency: .usd)
    ScrollView {
        BillTimeline(bills: bills.filter { !$0.isPaid }, money: money) { _ in }
        ForEach(bills) { BillRow(status: $0, money: money, onTogglePaid: {}, onEdit: {}) }
    }
    .padding(Space.edge)
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
