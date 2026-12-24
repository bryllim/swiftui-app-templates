import SwiftUI

/// The bag, set like a receipt under its own total.
struct BagScreen: View {
    let model: BagViewModel
    let open: OpenProduct
    let checkout: () -> Void
    let browse: () -> Void
    @FocusState private var isTypingCode: Bool
    @Environment(\.motion) private var motion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading:
                    receipt(StandIn.bag).padding(.horizontal, 20).padding(.bottom, 40).standIn("Loading your bag")
                case .empty:
                    StatePanel(mood: .empty, title: "Your bag is empty", message: "Things you add will be kept here.", actionTitle: "Go to the shop", action: browse)
                case .failed(let fault):
                    StatePanel(fault: fault, about: "your bag") { Task { await model.load() } }
                case .loaded(let contents):
                    receipt(contents).padding(.horizontal, 20).padding(.bottom, 40)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Out of the way while a code is typed, or it would sit between the field and the keys.
            if model.state.value != nil || model.state.isLoading, !isTypingCode {
                Group {
                    if model.state.isLoading { checkOut.standIn("Loading").accessibilityHidden(true) } else { checkOut }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
                .background { PageFade().padding(.top, -PageFade.usual - 4) }
            }
        }
        .background(.ground)
        .task { await model.load() }
    }

    private var checkOut: some View { Button("Check out", action: checkout).buttonStyle(PrimaryButtonStyle()) }

    private func receipt(_ contents: BagContents) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(contents.totals.total.exact)
                    .type(.display)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(contents.totals.total.minor)))
                    .foregroundStyle(.type)
                    .accessibilityLabel("Bag. Total \(contents.totals.total.exact)")
                    .accessibilityAddTraits(.isHeader)
                Text(summary(contents)).type(.label).foregroundStyle(.typeSoft)
            }
            .padding(.top, 22)
            .padding(.bottom, 34)
            if !model.adjustments.isEmpty { adjustments }
            ForEach(contents.lines) { line in
                BagLineRow(line: line, open: open) { quantity in
                    withAnimation(motion(Motion.settle)) { model.setQuantity(quantity, of: line) }
                }
                .transition(motion.isReduced ? .opacity : .blurFade)
            }
            Hairline()
            CodeEntry(result: contents.code, isFocused: $isTypingCode) { code in withAnimation(motion(Motion.settle)) { model.apply(code: code) } }
                .padding(.top, 26)
            TotalsLedger(totals: contents.totals, delivery: contents.delivery, codeName: contents.code.appliedName).padding(.top, 34)
            if contents.delivery.canBeFree, let short = contents.totals.untilFreeDelivery {
                Text("\(short.exact) more for free delivery").type(.label).foregroundStyle(.typeSoft).padding(.top, 16)
            }
        }
    }

    private func summary(_ contents: BagContents) -> String {
        let count = contents.lines.reduce(0) { $0 + $1.quantity }, days = contents.delivery.arrival(from: Date()).dayText
        return "\(count) \(count == 1 ? "item" : "items"), \(contents.delivery == .collect ? "ready" : "arriving") \(days)"
    }

    private var adjustments: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(model.adjustments, id: \.self) { Text($0).type(.label) }
            }
            .foregroundStyle(.type)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            IconButton(.close, label: "Dismiss") { withAnimation(motion(Motion.settle)) { model.dismissAdjustments() } }.padding(.trailing, -12)
        }
        .padding(.bottom, 16)
    }
}

private extension Pricing.CodeResult {
    var appliedName: String? { if case .applied(let code, _) = self { code.id } else { nil } }
}

private struct BagLineRow: View {
    let line: BagContents.Line
    let open: OpenProduct
    let change: (Int) -> Void
    @State private var box = FrameBox()
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            SwipeToRemove { change(0) } content: {
                HStack(alignment: .center, spacing: 18) {
                    picture
                    if typeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 4) { words; sum; stepper.padding(.leading, -14) }
                        Spacer(minLength: 0)
                    } else {
                        words.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 0) {
                            sum
                            stepper.padding(.trailing, -14).padding(.bottom, -10)
                        }
                    }
                }
                .padding(.vertical, 16)
            }
        }
    }

    private var picture: some View {
        let size = line.product.shelfSize(in: 76)
        return Button { open(line.key, box.object) } label: {
            ProductPicture(product: line.product, variant: line.variant, box: box)
                .frame(width: size.width, height: size.height)
                .frame(width: 76, height: 72, alignment: .bottom)
                .contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel("Open \(line.product.name)")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(line.product.name).type(.label).foregroundStyle(.type)
            Text(line.variant.name).type(.label).foregroundStyle(.typeSoft)
        }
    }

    private var sum: some View {
        Text(line.sum.exact).type(.figure).foregroundStyle(.type).contentTransition(.numericText(value: Double(line.sum.minor))).lineLimit(1)
    }

    private var stepper: some View { QuantityStepper(quantity: line.quantity, limit: line.limit, name: line.product.name, change: change) }
}

private struct CodeEntry: View {
    let result: Pricing.CodeResult
    var isFocused: FocusState<Bool>.Binding
    let apply: (String) -> Void
    @State private var text = ""

    var body: some View {
        if case .applied(let code, let amount) = result {
            HStack(spacing: 10) {
                IconView(.check, size: 16)
                Text("\(code.id) takes off \(amount.exact)").type(.label)
                Spacer(minLength: 0)
                Button("Remove") { text = ""; apply("") }.buttonStyle(TextButtonStyle())
            }
            .foregroundStyle(.type)
            .transition(.blurFade)
        } else {
            HStack(alignment: .bottom, spacing: 20) {
                FormField(label: "Discount code", text: $text, problem: problem, isFocused: isFocused.wrappedValue)
                    .focused(isFocused)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { apply(text) }
                Button("Apply") {
                    isFocused.wrappedValue = false
                    apply(text)
                }
                .buttonStyle(TextButtonStyle())
                .opacity(text.isEmpty ? 0.4 : 1)
                .disabled(text.isEmpty)
            }
            .transition(.blurFade)
            .onAppear {
                if case .unknown(let typed) = result { text = typed }
                if case .needs(let code, _) = result { text = code.id }
            }
        }
    }

    private var problem: String? {
        switch result {
        case .unknown(let typed): "We do not know the code \(typed)."
        case .needs(let code, let short): "\(code.id) starts at \(code.minimum.tag). You are \(short.exact) short."
        case .none, .applied: nil
        }
    }
}

#Preview("Loaded") { BagScreen(model: BagViewModel(repository: PreviewShop.repository()), open: { _, _ in }, checkout: {}, browse: {}) }
#Preview("Loading") { BagScreen(model: BagViewModel(repository: PreviewShop.repository(PreviewShop.loading)), open: { _, _ in }, checkout: {}, browse: {}) }
#Preview("Empty") { BagScreen(model: BagViewModel(repository: PreviewShop.repository(PreviewShop.empty)), open: { _, _ in }, checkout: {}, browse: {}) }
#Preview("Error") { BagScreen(model: BagViewModel(repository: PreviewShop.repository(PreviewShop.failed)), open: { _, _ in }, checkout: {}, browse: {}) }
