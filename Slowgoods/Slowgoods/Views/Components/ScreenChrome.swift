import SwiftUI

/// The title at the top of a page.
struct ScreenTitle: View {
    let title: String

    var body: some View {
        DisplayText(title, style: .word)
            .foregroundStyle(.type)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 26)
    }
}

/// Plain ground behind the clock, for pages that scroll under it.
struct ClockCover: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0).background(.ground, ignoresSafeAreaEdges: .top)
            PageFade(edge: .top, depth: 14).frame(height: 14)
        }
        .accessibilityHidden(true)
    }
}

struct Hairline: View {
    @Environment(\.isStandIn) private var isStandIn

    var body: some View { Rectangle().fill(isStandIn ? Tone.pale : .rule).frame(height: 0.5).accessibilityHidden(true) }
}

/// Swipe from the left edge to go back, as anywhere else on the phone.
private struct EdgeSwipeBack: ViewModifier {
    let action: () -> Void
    @State private var pull = 0.0
    @Environment(\.motion) private var motion

    func body(content: Content) -> some View {
        content
            .offset(x: pull)
            .overlay(alignment: .leading) {
                Color.clear
                    .frame(width: 18)
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 8, coordinateSpace: .global)
                            .onChanged { pull = max($0.translation.width, 0) * 0.5 }
                            .onEnded { value in
                                let goes = value.predictedEndTranslation.width > 160
                                withAnimation(motion(Motion.settle)) { pull = 0 }
                                if goes { action() }
                            }
                    )
                    .accessibilityHidden(true)
            }
            .accessibilityAction(.escape, action)
    }
}

extension View {
    func swipeBack(_ action: @escaping () -> Void) -> some View { modifier(EdgeSwipeBack(action: action)) }
}

/// A row of two texts that becomes two lines when type is very large.
struct LedgerRow: View {
    let label: String
    let value: String
    /// A quieter second line under the label.
    var note: String?
    var style: TypeStyle = .figure
    var tone: Tone = .type

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).type(style).lineLimit(1)
                    if let note { Text(note).type(style).lineLimit(1).foregroundStyle(.typeSoft) }
                }
                Spacer(minLength: 12)
                Text(value).type(style).lineLimit(1).contentTransition(.numericText())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).type(style)
                if let note { Text(note).type(style).foregroundStyle(.typeSoft) }
                Text(value).type(style)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(tone)
        .accessibilityElement(children: .combine)
    }
}

/// The sums, set the same way in the bag, at checkout and on an order.
struct TotalsLedger: View {
    let totals: Pricing.Totals
    let delivery: DeliveryMethod
    var codeName: String?
    @Environment(\.motion) private var motion

    var body: some View {
        VStack(spacing: 9) {
            LedgerRow(label: "Goods", value: totals.goods.exact)
            if totals.discount > .zero {
                LedgerRow(label: codeName.map { "Code \($0)" } ?? "Discount", value: "−\(totals.discount.exact)")
            }
            LedgerRow(label: "\(delivery.name) delivery", value: totals.delivery == .zero ? "Free" : totals.delivery.exact)
            if !totals.taxIsIncluded { LedgerRow(label: "Tax", value: totals.tax.exact) }
            Hairline().padding(.vertical, 6)
            LedgerRow(label: "Total", value: totals.total.exact, style: .button)
            if totals.taxIsIncluded {
                LedgerRow(label: "Including tax", value: totals.tax.exact, tone: .typeSoft)
            }
        }
        .animation(motion(Motion.nudge), value: totals)
    }
}

#Preview("Ledger") {
    TotalsLedger(totals: Pricing.standard.totals(lines: [(Money(major: 86), 1), (Money(major: 16, 50), 2)], delivery: .express, code: "SLOWLY"), delivery: .express, codeName: "SLOWLY")
        .padding().background(.ground)
}
