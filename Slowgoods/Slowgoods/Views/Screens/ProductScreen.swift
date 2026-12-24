import SwiftUI

/// One object, large, that turns under a finger. It arrives from wherever it was tapped and goes back there afterwards.
struct ProductScreen: View {
    let model: ProductViewModel
    /// Where the object was on the page before, in global coordinates. Zero when it came from nowhere.
    let source: CGRect
    let bagCount: Int?
    var isCounting = false
    let fly: (Flight) -> Void
    let openBag: () -> Void
    let close: () -> Void

    /// 0 while the object is still in the shop, 1 when it is on its own page.
    @State private var arrival = 0.0
    @State private var traveller: Photograph?
    /// Where the traveller lands. Fixed at the start, so a scroll cannot move it half way.
    @State private var landing = CGRect.zero
    @State private var table = Turntable()
    @State private var stage = FrameBox()
    @State private var bagBox = FrameBox()
    @State private var refusal: String?
    /// Says "Added" on the button for a moment. Counts, so a second tap starts the moment again.
    @State private var added = 0
    @State private var saysAdded = false
    /// Name, kind and one row of finishes.
    @ScaledMetric(relativeTo: .footnote) private var choicesHeight = 154.0
    @Environment(\.motion) private var motion

    private var travels: Bool { source.width > 1 && !motion.isReduced }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .top) {
                Rectangle().fill(.ground).ignoresSafeArea().opacity(arrival)
                page(proxy).opacity(arrival)
                header.opacity(arrival)
                if let traveller { Travelling(photograph: traveller, from: source, to: landing, progress: arrival) }
            }
        }
        .overlay(alignment: .bottom) {
            if let refusal {
                Toast(message: refusal) { withAnimation(motion(Motion.settle)) { self.refusal = nil } }
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
        .swipeBack(leave)
        .task { await arrive() }
    }

    // MARK: Coming and going

    private func arrive() async {
        // If the catalogue is slow, stop waiting for the object and show the page loading.
        let patience = Task {
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { withAnimation(Motion.fade) { arrival = 1 } }
        }
        await model.load()
        patience.cancel()
        guard travels, arrival == 0, model.state.value != nil else { return withAnimation(Motion.fade) { arrival = 1 } }
        // The page has to be laid out, and its picture taken, before there is anything to travel.
        for _ in 0..<40 where table.photograph == nil { try? await Task.sleep(for: .milliseconds(16)) }
        (traveller, landing) = (table.photograph, stage.object)
        withAnimation(motion(Motion.travel)) { arrival = 1 } completion: { traveller = nil }
    }

    private func leave() {
        guard travels, let photograph = table.photograph, stage.rect.maxY > 0 else {
            return withAnimation(Motion.fade) { arrival = 0 } completion: { close() }
        }
        (traveller, landing) = (photograph, stage.object)
        withAnimation(motion(Motion.travel)) { arrival = 0 } completion: { close() }
    }

    // MARK: Page

    private func page(_ proxy: GeometryProxy) -> some View {
        ScrollView {
            switch model.state {
            case .loading:
                if let product = placeholder { contents(product, product.variant(model.wantedVariant) ?? product.leading, room: proxy.size.height).standIn("Loading the product") }
            case .empty:
                StatePanel(mood: .empty, title: "No longer made", message: "This product has left the shop.", actionTitle: "Back to the shop", action: leave)
            case .failed(let fault):
                StatePanel(fault: fault, about: "this product") { Task { await model.load() } }
            case .loaded(let product):
                contents(product, model.selection, room: proxy.size.height)
            }
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Group {
                if let product = model.state.value {
                    buy(product)
                } else if model.state.isLoading, let product = placeholder {
                    buy(product).standIn("Loading").accessibilityHidden(true)
                }
            }
            .background { PageFade().padding(.top, -PageFade.usual - 8).ignoresSafeArea(edges: .bottom) }
        }
    }

    /// The product itself where the shop had it, or one of a likely shape.
    private var placeholder: Product? { model.expected ?? StandIn.catalogue.product(model.productID) ?? StandIn.catalogue.products.first }

    private func contents(_ product: Product, _ variant: Variant?, room: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let variant { first(product, variant, room: room) }
            ProductDetails(product: product).padding(.top, 64)
        }
        .padding(.bottom, 40)
    }

    /// What is seen before any scrolling: the object, its name under its foot, and the choices.
    private func first(_ product: Product, _ variant: Variant, room: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: stageHeight(room))
            DisplayText(product.name, style: .display).padding(.top, -Self.lift)
            HStack(alignment: .firstTextBaseline) {
                Text(product.kind).type(.label).foregroundStyle(.typeSoft)
                Spacer(minLength: 16)
                Text(product.price.tag).type(.figure)
            }
            .padding(.top, 12)
            WrapLayout(spacing: 0) {
                ForEach(product.variants) { option in
                    TextChoice(title: option.name, isChosen: option.id == variant.id, isGone: option.isSoldOut) {
                        withAnimation(motion(Motion.settle)) { model.choose(option) }
                    }
                    .padding(.trailing, 22)
                }
            }
            .padding(.top, 4)
        }
        .foregroundStyle(.type)
        .padding(.horizontal, 20)
        // As tall as the page, so the first view is only the object and what there is to decide.
        .frame(minHeight: room - 76, alignment: .top)
        // The floor is under the name and the object is over it.
        .background(alignment: .top) {
            TableTop(photograph: table.photograph, part: .floor).opacity(traveller == nil ? 1 : 0).modifier(Staged(height: stageHeight(room), presence: product.form.presence))
        }
        .overlay(alignment: .top) {
            TurntableView(subject: .product(product.form, variant.colours), facing: product.form.displayYaw, name: product.name, table: table, box: stage)
                .opacity(traveller == nil ? 1 : 0)
                .modifier(Staged(height: stageHeight(room), presence: product.form.presence))
        }
    }

    /// How far the box of the name reaches up past the object's foot. The box has empty space at the top, and only
    /// that may overlap: the dot of a j must clear the widest foot at any angle.
    static let lift = 8.0

    /// As much as leaves the choices in view above the button.
    private func stageHeight(_ room: Double) -> Double { max(min(room * 0.69, room - 76 - choicesHeight), 220) }

    private var header: some View {
        HStack(spacing: 14) {
            IconButton(.back, label: "Back", action: leave).padding(.leading, -12)
            Spacer()
            Button(model.isSaved ? "Saved" : "Save") {
                Haptics.tap()
                Task { await model.toggleSaved() }
            }
            .buttonStyle(HeaderWordStyle(isOn: model.isSaved))
            .accessibilityAddTraits(model.isSaved ? .isSelected : [])
            BagWord(count: bagCount, isCounting: isCounting, box: bagBox, action: openBag)
        }
        .padding(.horizontal, 20)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background { PageFade(edge: .top).padding(.bottom, -PageFade.usual).ignoresSafeArea(edges: .top) }
    }

    // MARK: Buying

    private func buy(_ product: Product) -> some View {
        Button { add(product) } label: {
            ZStack {
                if saysAdded {
                    HStack(spacing: 8) {
                        IconView(.check, size: 16)
                        Text("Added")
                    }
                } else {
                    Text(buttonTitle).transition(.blurFade)
                }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(model.offer == .soldOut)
        .accessibilityLabel(buttonTitle)
        .accessibilityValue(product.price.tag)
        .task(id: added) {
            guard added > 0 else { return }
            try? await Task.sleep(for: .seconds(1.3))
            if !Task.isCancelled { withAnimation(motion(Motion.settle)) { saysAdded = false } }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var buttonTitle: String {
        switch model.offer {
        case .add: "Add to bag"
        case .soldOut: "Sold out"
        case .limitReached(let limit): limit == 1 ? "The last one is in your bag" : "All \(limit) are in your bag"
        }
    }

    private func add(_ product: Product) {
        // Everything the eye is waiting for happens inside the tap. Only a bag still loading is worth a wait.
        if let outcome = model.addNow() { return react(outcome, product) }
        Task { react(await model.add(), product) }
    }

    private func react(_ outcome: ProductViewModel.AddOutcome, _ product: Product) {
        switch outcome {
        case .added:
            (saysAdded, added) = (true, added + 1)
            // The picture already on the table, so nothing has to be drawn before it leaves.
            if let photograph = table.photograph { fly(Flight(photograph: photograph, from: stage.object, to: bagBox.rect)) }
            Haptics.tap()
            AccessibilityNotification.Announcement("\(product.name) added to bag").post()
        case .refused(let reason):
            Haptics.refuse()
            withAnimation(motion(Motion.settle)) { refusal = reason }
        }
    }
}

/// Where the object stands, for both halves of its picture.
private struct Staged: ViewModifier {
    let height: Double
    let presence: Double

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 24 + (1 - presence) * 172)
            .padding(.top, 58 + (1 - presence) * (height - 58))
            .frame(height: height)
    }
}

private struct HeaderWordStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .type(.button)
            .foregroundStyle(.type)
            .underlined(isOn)
            .opacity(configuration.isPressed ? 0.45 : 1)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
    }
}

/// The object between two pages. Animatable, so its place and size come from the same step.
private struct Travelling: View, Animatable {
    let photograph: Photograph
    let from: CGRect
    let to: CGRect
    var progress: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * progress }
        return ObjectAt(photograph: photograph, rect: CGRect(x: mix(from.minX, to.minX), y: mix(from.minY, to.minY),
                                                             width: max(mix(from.width, to.width), 1), height: max(mix(from.height, to.height), 1)))
    }
}

private struct ProductPreview: View {
    let model: ProductViewModel

    init(_ scenario: ScenarioRepository.Scenario) {
        let repository = PreviewShop.repository(scenario)
        model = ProductViewModel(key: ItemKey(productID: "boil", variantID: "walnut"), repository: repository,
                                 bag: BagViewModel(repository: repository), saved: SavedViewModel(repository: repository))
    }

    var body: some View { ProductScreen(model: model, source: .zero, bagCount: 2, fly: { _ in }, openBag: {}, close: {}) }
}

#Preview("Loaded") { ProductPreview(PreviewShop.loaded) }
#Preview("Loading") { ProductPreview(PreviewShop.loading) }
#Preview("Empty") { ProductPreview(PreviewShop.empty) }
#Preview("Error") { ProductPreview(PreviewShop.failed) }
