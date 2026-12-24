import SwiftUI

/// Minus, a rolling number, plus. At one, minus becomes a bin, because that is what it would do. One adjustable element to VoiceOver.
struct QuantityStepper: View {
    let quantity: Int
    let limit: Int
    let name: String
    let change: (Int) -> Void
    @Environment(\.motion) private var motion

    var body: some View {
        HStack(spacing: 0) {
            button(quantity > 1 ? .minus : .bin, enabled: true) { change(quantity - 1) }
            Text(quantity, format: .number)
                .type(.figure)
                .contentTransition(.numericText(value: Double(quantity)))
                .animation(motion(Motion.nudge), value: quantity)
                .frame(minWidth: 20)
            button(.plus, enabled: quantity < limit) { change(quantity + 1) }
        }
        .foregroundStyle(.type)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quantity of \(name)")
        .accessibilityValue(quantity == limit ? "\(quantity), the most available" : "\(quantity)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if quantity < limit { change(quantity + 1) }
            case .decrement: if quantity > 1 { change(quantity - 1) }
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Remove") { change(0) }
    }

    private func button(_ icon: Icon, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick()
            action()
        } label: {
            IconView(icon, size: icon == .bin ? 16 : 14)
                .id(icon)
                .transition(.blurFade)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .opacity(enabled ? 1 : 0.25)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(!enabled)
    }
}

/// One of several, or on and off, as a word. The chosen one is underlined.
struct TextChoice: View {
    let title: String
    let isChosen: Bool
    /// Struck through: it can be looked at but not bought.
    var isGone = false
    /// True when several can be chosen at once.
    var isToggle = false
    let choose: () -> Void
    @Environment(\.motion) private var motion

    var body: some View {
        Button {
            Haptics.tick()
            choose()
        } label: {
            Text(title)
                .strikethrough(isGone, color: nil)
                .type(.label)
                .foregroundStyle(isChosen ? Tone.type : .typeSoft)
                .underlined(isChosen)
                .frame(minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(motion(Motion.nudge), value: isChosen)
        .accessibilityLabel(isGone ? "\(title), sold out" : title)
        .accessibilityAddTraits(isToggle ? .isToggle : .isButton)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// One of several, as a line of a receipt: the name, a detail and what it costs. A tick marks the chosen one.
struct ChoiceRow: View {
    let title: String
    let detail: String
    let price: String
    let isChosen: Bool
    let choose: () -> Void
    @Environment(\.motion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button {
            guard !isChosen else { return }
            Haptics.tick()
            choose()
        } label: {
            HStack(alignment: .center, spacing: 12) {
                let words = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                words {
                    Text(title).type(.label).frame(minWidth: 66, alignment: .leading)
                    Text(detail).type(.figure).foregroundStyle(.typeSoft).frame(maxWidth: .infinity, alignment: .leading)
                    Text(price).type(.figure)
                }
                IconView(.check, size: 16).opacity(isChosen ? 1 : 0)
            }
            .foregroundStyle(isChosen ? Tone.type : .typeSoft)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 46)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(motion(Motion.nudge), value: isChosen)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// The ways an order can travel. Used at checkout.
struct DeliveryChoices: View {
    let contents: BagContents
    let choose: (DeliveryMethod) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(DeliveryMethod.allCases) { method in
                Hairline()
                ChoiceRow(title: method.name, detail: method.arrival(from: Date()).dayText, price: price(method), isChosen: contents.delivery == method) { choose(method) }
            }
            Hairline()
        }
    }

    private func price(_ method: DeliveryMethod) -> String {
        let isFree = method.price == .zero || (method.canBeFree && contents.totals.goods >= Pricing.standard.freeDeliveryFrom)
        return isFree ? "Free" : method.price.exact
    }
}

/// A labelled line to write on. The label stays put, so it can still be read once the field is full.
struct FormField: View {
    let label: String
    @Binding var text: String
    var problem: String?
    var isFocused = false
    @Environment(\.isStandIn) private var isStandIn

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(problem ?? label)
                .type(.label)
                .foregroundStyle(problem == nil ? Tone.typeSoft : .type)
                .id(problem ?? label)
                .transition(.blurFade)
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .type(.body)
                .foregroundStyle(.type)
                .tint(Tone.type)
                .frame(minHeight: 32)
                // An empty field has nothing to stand in for.
                .opacity(isStandIn ? 0 : 1)
            Rectangle()
                .fill(isStandIn ? Tone.pale : isFocused || problem != nil ? .type : .rule)
                .frame(height: problem != nil ? 2 : 1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(problem.map { "\(label). \($0)" } ?? label)
    }
}

/// A picture, a name, a line about it, and what it came to. Used for anything already chosen or bought.
/// At the accessibility sizes the price moves under the words, which would otherwise break mid-word beside it.
struct ItemRow: View {
    let form: ObjectForm
    let colours: Colourway
    let title: String
    let detail: String
    let price: Money
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Thumbnail(form: form, colours: colours)
            let words = VStack(alignment: .leading, spacing: 1) {
                Text(title).type(.label).foregroundStyle(.type)
                Text(detail).type(.label).foregroundStyle(.typeSoft)
            }
            .multilineTextAlignment(.leading)
            let amount = Text(price.exact).type(.figure).foregroundStyle(.type).fixedSize()
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 3) { words; amount }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: 8)
                amount
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Controls") {
    @Previewable @State var quantity = 2
    @Previewable @State var text = "Wilgenkade 18"
    VStack(alignment: .leading, spacing: 24) {
        QuantityStepper(quantity: quantity, limit: 4, name: "Morning mug") { quantity = max($0, 1) }
        HStack(spacing: 20) {
            TextChoice(title: "Walnut", isChosen: true) {}
            TextChoice(title: "Oak", isChosen: false) {}
            TextChoice(title: "Black", isChosen: false, isGone: true) {}
        }
        ChoiceRow(title: "Standard", detail: "Tue 9 Dec", price: "Free", isChosen: true) {}
        FormField(label: "Street and number", text: $text)
        FormField(label: "Email", text: .constant("ines@"), problem: "Check the email address.")
        ItemRow(form: .mug, colours: Colourway(main: .celadon, accent: .chalk), title: "Morning mug", detail: "Celadon", price: Money(major: 32))
    }
    .padding()
    .background(.ground)
}
