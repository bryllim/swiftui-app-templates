import SwiftUI

/// One entry: what it was, where it was filed, what it cost.
struct TransactionRow: View {
    let item: TransactionItem
    let money: MoneyFormat
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).typeStyle(.label).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                HStack(spacing: 6) {
                    Icon(symbol: item.symbol, size: 16)
                    Text(item.subtitle ?? item.title).typeStyle(.caption).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                }
                .foregroundStyle(Palette.inkSoft)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: amount).typeStyle(.amount)
        }
        .padding(.vertical, 12)
        .frame(minHeight: Space.target)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Spending is the ordinary case and goes unmarked. Money coming in carries a plus.
    private var amount: String {
        item.transaction.kind == .expense
            ? money.string(item.transaction.amount)
            : money.signed(item.transaction.amount)
    }
}

/// Slides a row aside to show edit and delete. Built on a horizontal scroll view, so the system
/// decides whether a drag is a swipe or a scroll. VoiceOver gets the same two as actions.
struct SwipeRow<Content: View>: View {
    /// Room in front of the row that it never slides over.
    let leading: CGFloat
    let onEdit: () -> Void
    let onDelete: () -> Void
    @ViewBuilder let content: Content

    private enum Part: Hashable { case row, actions }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: Part? = .row
    private let actionWidth: CGFloat = 76
    /// Where a row sliding away fades out, just short of the column in front of it.
    private static var fade: CGFloat { 14 }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                Button(action: onEdit) { content.padding(.leading, Self.fade).padding(.trailing, Space.edge) }
                    .buttonStyle(PressableStyle())
                    // On the row itself: on the scroll view they would belong to an element nobody lands on.
                    .accessibilityAction(named: "Edit", onEdit)
                    .accessibilityAction(named: "Delete", onDelete)
                    .containerRelativeFrame(.horizontal)
                    .id(Part.row)
                HStack(spacing: 0) {
                    action(.pencil, "Edit", fill: Palette.raised, text: Palette.ink) {
                        close()
                        onEdit()
                    }
                    action(.trash, "Delete", fill: Palette.ink, text: Palette.onInk, perform: onDelete)
                }
                .id(Part.actions)
                .accessibilityHidden(true)
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $position)
        .scrollIndicators(.hidden)
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: Self.fade)
                Color.black
            }
        }
        .padding(.leading, leading - Self.fade)
    }

    private func close() { withAnimation(Motion.touch.animation(reduced: reduceMotion)) { position = .row } }

    private func action(
        _ icon: IconName, _ title: String, fill: Tone, text: Tone, perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) {
            VStack(spacing: 3) {
                Icon(icon, size: 22, maximumScale: 1.2)
                Text(title).typeStyle(.small, maximumScale: 1.3)
            }
            .foregroundStyle(text)
            .frame(width: actionWidth)
            .frame(maxHeight: .infinity)
            .background(fill)
        }
        .buttonStyle(PressableStyle())
    }
}

#Preview("Rows") {
    let ledger = SeedLedger.make(today: Day(2026, 5, 20))
    let items = TransactionItem.items(ledger.transactions, in: ledger).prefix(9)
    ScrollView {
        VStack(spacing: 0) {
            ForEach(items) { item in
                SwipeRow(leading: Space.edge, onEdit: {}, onDelete: {}) {
                    TransactionRow(item: item, money: MoneyFormat(currency: .usd))
                }
            }
        }
    }
    .foregroundStyle(Palette.ink)
    .background(Palette.ground)
}
