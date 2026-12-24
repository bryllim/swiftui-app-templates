import SwiftUI

/// Address and delivery, then a last look, on one button: it says Review, and then what there is to pay.
/// The machine in the view model decides which is showing.
struct CheckoutScreen: View {
    @Bindable var model: CheckoutViewModel
    let close: () -> Void
    let follow: (Order) -> Void
    @FocusState private var focus: Address.Field?
    @Environment(\.motion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack {
            Rectangle().fill(.ground).ignoresSafeArea()
            if let order = model.machine.order {
                PlacedMoment(order: order, isEarlierTry: model.isEarlierTry, follow: { follow(order) }, close: close)
                    .transition(.opacity)
            } else {
                form.transition(.opacity)
            }
        }
        .animation(motion(Motion.settle), value: model.machine.order?.id)
        .task { await model.load() }
        .sensoryFeedback(.success, trigger: model.machine.order?.id) { _, now in now != nil }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading: addressStep(StandIn.bag).standIn("Preparing checkout")
                case .empty:
                    StatePanel(mood: .empty, title: "Your bag is empty", message: "Add something first.", actionTitle: "Back to the shop", action: close).padding(.top, 40)
                case .failed(let fault):
                    StatePanel(fault: fault, about: "the latest prices") { Task { await model.load() } }.padding(.top, 40)
                case .loaded(let contents):
                    switch model.machine.state {
                    case .address: addressStep(contents).transition(step(from: .leading))
                    case .payment(let address), .placing(let address): paymentStep(contents, address).transition(step(from: .trailing))
                    case .placed: EmptyView()
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if let contents = model.state.value {
                    action(contents)
                } else if model.state.isLoading {
                    action(StandIn.bag).standIn("Loading").accessibilityHidden(true)
                }
            }
            .background { PageFade().padding(.top, -PageFade.usual - 4).ignoresSafeArea(edges: .bottom) }
        }
        .swipeBack(goBack)
    }

    private func step(from edge: Edge) -> AnyTransition {
        motion.isReduced ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private func goBack() {
        if case .payment = model.machine.state {
            withAnimation(motion(Motion.settle)) { model.changeAddress() }
        } else if !model.machine.isPlacing {
            close()
        }
    }

    private var isPaying: Bool { if case .address = model.machine.state { false } else { true } }

    private var header: some View {
        HStack(spacing: 6) {
            IconButton(isPaying ? .back : .close, label: isPaying ? "Back to address" : "Close checkout", action: goBack)
                .disabled(model.machine.isPlacing)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .background { PageFade(edge: .top, depth: 20).padding(.bottom, -20).ignoresSafeArea(edges: .top) }
    }

    // MARK: The button

    /// The same button from the first field to the last tap. Its words change; it never moves.
    private func action(_ contents: BagContents) -> some View {
        let total = contents.totals.total.exact
        return Button {
            guard isPaying else { return submit() }
            Haptics.tap()
            Task { await model.pay() }
        } label: {
            ZStack {
                if model.machine.isPlacing {
                    HStack(spacing: 10) {
                        SteelBall(mood: .waiting, size: 20)
                        Text("Placing your order")
                    }
                    .transition(.blurFade)
                } else {
                    Text(isPaying ? "Pay \(total)" : "Review").contentTransition(.numericText()).id(isPaying).transition(.blurFade)
                }
            }
            .animation(motion(Motion.settle), value: model.machine.isPlacing)
        }
        .buttonStyle(PrimaryButtonStyle())
        .allowsHitTesting(!model.machine.isPlacing)
        .accessibilityLabel(model.machine.isPlacing ? "Placing your order" : isPaying ? "Pay \(total). Demo, nothing is charged." : "Review your order")
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    // MARK: Address

    private func addressStep(_ contents: BagContents) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DisplayText(contents.delivery == .collect ? "Who is collecting" : "Where to", style: .word).contentTransition(.opacity).padding(.bottom, 24)
            VStack(spacing: 18) {
                field(.name, "Name", .name, capitals: .words)
                field(.email, "Email, for the receipt", .emailAddress, keyboard: .emailAddress, capitals: .never)
                field(.street, "Street and number", .fullStreetAddress, capitals: .words)
                let pair = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                pair {
                    field(.postcode, "Postcode", .postalCode, capitals: .characters).frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 130)
                    field(.town, "Town", .addressCity, capitals: .words)
                }
            }
            Text("Kept on this phone for next time.").type(.label).foregroundStyle(.typeSoft).padding(.top, 14)
            Text("Delivery").type(.heading).padding(.top, 34).padding(.bottom, 10).accessibilityAddTraits(.isHeader)
            DeliveryChoices(contents: contents) { method in withAnimation(motion(Motion.settle)) { model.choose(method) } }
        }
        .foregroundStyle(.type)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 24)
        .animation(motion(Motion.nudge), value: model.problems)
        .onChange(of: focus) { old, _ in if let old { model.left(old) } }
    }

    private func field(_ field: Address.Field, _ label: String, _ content: UITextContentType, keyboard: UIKeyboardType = .default,
                       capitals: TextInputAutocapitalization) -> some View {
        FormField(label: label, text: $model.address[field], problem: model.problems[field], isFocused: focus == field)
            .focused($focus, equals: field)
            .textContentType(content)
            .keyboardType(keyboard)
            .textInputAutocapitalization(capitals)
            .autocorrectionDisabled()
            .submitLabel(field == .town ? .done : .next)
            .onSubmit {
                guard field != .town else { return submit() }
                let all = Address.Field.allCases
                focus = all.firstIndex(of: field).map { all[min($0 + 1, all.count - 1)] }
            }
            .onTapGesture { focus = field }
    }

    private func submit() {
        var missed: Address.Field?
        withAnimation(motion(Motion.settle)) { missed = model.continueToPayment() }
        focus = missed
        if missed != nil { Haptics.refuse() }
    }

    // MARK: Payment

    private func paymentStep(_ contents: BagContents, _ address: Address) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let fault = model.machine.fault {
                problem(fault).padding(.bottom, 40)
            } else {
                DisplayText("Review", style: .word).padding(.bottom, 22)
            }
            ForEach(contents.lines) { line in
                Hairline()
                ItemRow(form: line.product.form, colours: line.variant.colours,
                        title: line.quantity > 1 ? "\(line.quantity) × \(line.product.name)" : line.product.name, detail: line.variant.name, price: line.sum)
            }
            Hairline()
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(contents.delivery == .collect ? "Collected by \(address.name)" : "To \(address.name)")
                    Text("\(address.street), \(address.postcode) \(address.town)").foregroundStyle(.typeSoft)
                    Text("\(contents.delivery.name), \(contents.delivery.arrival(from: Date()).dayText)").foregroundStyle(.typeSoft)
                }
                .type(.label)
                Spacer(minLength: 8)
                Button("Change", action: goBack).buttonStyle(TextButtonStyle()).disabled(model.machine.isPlacing)
            }
            .padding(.top, 14)
            .padding(.bottom, 30)
            TotalsLedger(totals: contents.totals, delivery: contents.delivery)
            DemoPayment(outcome: $model.demoOutcome, isLocked: model.machine.isPlacing).padding(.top, 40)
        }
        .foregroundStyle(.type)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .animation(motion(Motion.settle), value: model.machine.fault)
    }

    /// Takes the place of the title, so it is the first thing seen on coming back from a refused payment.
    private func problem(_ fault: ShopFault) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SteelBall(mood: .dulled, size: 112).frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 40)
            DisplayText(faultTitle(fault), style: .word)
            Text(faultMessage(fault)).type(.body).foregroundStyle(.typeSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .transition(motion.isReduced ? .opacity : .blurFade)
    }

    private func faultTitle(_ fault: ShopFault) -> String {
        switch fault {
        case .paymentDeclined: "Payment declined"
        case .soldOut: "Sold out"
        case .offline: "No connection"
        case .storage, .emptyBag: "That did not go through"
        }
    }

    private func faultMessage(_ fault: ShopFault) -> String {
        switch fault {
        case .paymentDeclined: "Nothing was charged and your bag is unchanged. You can try again."
        case .soldOut(let names): "\(names.formatted()) sold out while you were paying. Nothing was charged. Remove it from your bag to continue."
        case .offline: "We do not know yet if your order went through. Try again to find out. It cannot be placed twice."
        case .storage, .emptyBag: "Nothing was charged. Please try again."
        }
    }
}

/// Clearly not a payment form: it says so, asks for nothing, and lets you pick how it ends.
private struct DemoPayment: View {
    @Binding var outcome: DemoPaymentProvider.Outcome
    let isLocked: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Demo payment").type(.label)
            Text("No money moves and no card is needed. Choose how the bank answers.").type(.label).foregroundStyle(.typeSoft)
            HStack(spacing: 24) {
                TextChoice(title: "Approve", isChosen: outcome == .approve) { outcome = .approve }
                TextChoice(title: "Decline", isChosen: outcome == .decline) { outcome = .decline }
            }
        }
        .foregroundStyle(.type)
        .frame(maxWidth: .infinity, alignment: .leading)
        .disabled(isLocked)
        .opacity(isLocked ? 0.6 : 1)
    }
}

private struct CheckoutPreview: View {
    let model: CheckoutViewModel

    init(_ scenario: ScenarioRepository.Scenario) {
        model = CheckoutViewModel(repository: PreviewShop.repository(scenario), payment: DemoPaymentProvider())
    }

    var body: some View { CheckoutScreen(model: model, close: {}, follow: { _ in }) }
}

#Preview("Loaded") { CheckoutPreview(PreviewShop.loaded) }
#Preview("Loading") { CheckoutPreview(PreviewShop.loading) }
#Preview("Empty") { CheckoutPreview(PreviewShop.empty) }
#Preview("Error") { CheckoutPreview(PreviewShop.failed) }
