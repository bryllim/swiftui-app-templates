import SwiftUI

/// Large quiet digits on bare ground. A key only shows itself while it is held.
struct NumberPad: View {
    let currency: Currency
    /// Returns whether the key did anything.
    let press: (AmountEntry.Key) -> Bool
    var onRefused: () -> Void = {}

    init(currency: Currency, onRefused: @escaping () -> Void = {}, press: @escaping (AmountEntry.Key) -> Bool) {
        self.currency = currency
        self.onRefused = onRefused
        self.press = press
    }

    @State private var presses = 0
    @ScaledMetric(relativeTo: .title3) private var scaledHeight: CGFloat = 56

    @Environment(\.isShortSheet) private var isShort

    private var keyHeight: CGFloat { min(scaledHeight, isShort ? 46 : 64) }

    var body: some View {
        VStack(spacing: 2) {
            ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(row, id: \.self) { digit in key(.digit(digit)) { figure(String(digit)) } }
                }
            }
            HStack(spacing: 0) {
                if currency.fractionDigits > 0 {
                    key(.decimal) { figure(Locale.autoupdatingCurrent.decimalSeparator ?? ".") }
                        .accessibilityLabel("Decimal point")
                } else {
                    Color.clear.frame(height: keyHeight)
                }
                key(.digit(0)) { figure("0") }
                key(.delete) { Icon(.backspace, size: 26, maximumScale: 1.2).foregroundStyle(Palette.inkSoft) }
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in tap(.clear) })
                    .accessibilityLabel("Delete digit")
                    .accessibilityAction(named: "Clear amount") { tap(.clear) }
            }
        }
        .sensoryFeedback(Haptic.key, trigger: presses)
    }

    private func figure(_ text: String) -> some View {
        Text(verbatim: text).font(FontBook.font(FontCut(size: 30, weight: 400)))
    }

    private func tap(_ key: AmountEntry.Key) {
        if press(key) { presses += 1 } else { onRefused() }
    }

    private func key(_ key: AmountEntry.Key, @ViewBuilder face: () -> some View) -> some View {
        Button { tap(key) } label: { face() }.buttonStyle(KeyStyle(height: keyHeight))
    }
}

private struct KeyStyle: ButtonStyle {
    let height: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background {
                Circle().fill(Palette.lit)
                    .frame(width: height + 10, height: height + 10)
                    .scaleEffect(configuration.isPressed ? 1 : 0.8)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .scaleEffect(configuration.isPressed ? 1.12 : 1)
            .motion(.touch, value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// The pad and the one full-strength button under it: the foot of every form.
struct EntryFooter: View {
    let currency: Currency
    let title: String
    let canSave: Bool
    let press: (AmountEntry.Key) -> Bool
    var onRefused: () -> Void = {}
    let save: () async -> Void

    var body: some View {
        VStack(spacing: 10) {
            NumberPad(currency: currency, onRefused: onRefused, press: press).padding(.horizontal, 12)
            Button(title) { Task { await save() } }
                .buttonStyle(ActionStyle(fillsWidth: true))
                .disabled(!canSave)
                .padding(.horizontal, Space.edge)
        }
        .padding(.top, 6)
    }
}

#Preview("Footer") {
    @Previewable @State var entry = AmountEntry(currency: .usd)
    EntryFooter(currency: .usd, title: "Add", canSave: !entry.isZero, press: { entry.press($0) }, save: {})
        .foregroundStyle(Palette.ink)
        .background(Palette.sheet)
}
