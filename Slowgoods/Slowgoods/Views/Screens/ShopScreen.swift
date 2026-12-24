import SwiftUI

/// The shop opens as a lookbook, one object to a page, and runs on into an index of everything.
struct ShopScreen: View {
    let model: ShopViewModel
    let open: OpenProduct
    /// The page showing, counted from 0. The index comes after the last.
    @State private var page = 0
    @Environment(\.motion) private var motion

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets, height = proxy.size.height + insets.top + insets.bottom
            ScrollViewReader { reader in
                ScrollView {
                    content(insets: insets, height: height)
                        .onGeometryChange(for: Int.self) { Int((-$0.frame(in: .scrollView).minY / max(height, 1)).rounded()) } action: { page = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(LookbookPaging(pages: model.lookbook.count, height: height))
                .ignoresSafeArea()
                .onChange(of: model.state.value == nil) { _, _ in
                    // Opened at a category, there is no reason to leaf through the lookbook first.
                    if model.category != nil { reader.scrollTo(Self.indexID, anchor: .top) }
                }
            }
        }
        .overlay(alignment: .top) {
            // The lookbook runs up under the clock. The index scrolls, so there it stops short of it.
            ClockCover().opacity(page < model.lookbook.count ? 0 : 1)
        }
        .overlay(alignment: .top) { masthead }
        .background(.ground)
        .task { await model.load() }
    }

    private static let indexID = "index"
    private func reload() { Task { await model.load() } }

    /// The mark and the name, over the lookbook only.
    private var masthead: some View {
        let isShown = model.state.isLoading || (model.state.value != nil && page < model.lookbook.count)
        return HStack(spacing: 9) {
            SteelBall(mood: .resting, size: 18, isLively: false)
            Text("Slowgoods").type(.button).foregroundStyle(.type)
        }
        .frame(minHeight: 44)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .modifier(BlurFade(isAway: !isShown))
        .animation(motion(Motion.settle), value: isShown)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Slowgoods")
        .accessibilityAddTraits(.isHeader)
        .accessibilityHidden(!isShown)
    }

    @ViewBuilder private func content(insets: EdgeInsets, height: Double) -> some View {
        switch model.state {
        case .loading:
            page(StandIn.look, number: 1, count: 6, insets: insets, height: height).standIn("Loading the shop")
        case .empty:
            StatePanel(mood: .empty, title: "Nothing here yet", message: "The next batch is being made. Check back soon.", actionTitle: "Check again", action: reload)
                .padding(.top, insets.top)
        case .failed(let fault):
            StatePanel(fault: fault, about: "the shop", retry: reload).padding(.top, insets.top)
        case .loaded:
            let looks = model.lookbook
            // Not lazy: there are only a few pages, and this way each picture is ready before its page is turned to.
            VStack(spacing: 0) {
                ForEach(Array(looks.enumerated()), id: \.element.product.id) { index, look in
                    page(look, number: index + 1, count: looks.count, insets: insets, height: height)
                }
            }
            index(insets).id(Self.indexID)
        }
    }

    @ViewBuilder private func page(_ look: ShopViewModel.Look?, number: Int, count: Int, insets: EdgeInsets, height: Double) -> some View {
        if let look {
            LookPage(product: look.product, variant: look.variant, number: number, count: count, insets: insets, open: open).frame(height: height)
        }
    }

    private func index(_ insets: EdgeInsets) -> some View {
        VStack(alignment: .leading, spacing: 52) {
            CategoryWords(chosen: model.category, count: model.count) { category in
                withAnimation(motion(Motion.settle)) { model.show(category) }
            }
            ObjectIndex(products: model.index, open: open)
                .id(model.category)
                .transition(.opacity)
        }
        .padding(.top, insets.top + 14)
        .padding(.bottom, insets.bottom + 72)
    }
}

#Preview("Loaded") { ShopScreen(model: ShopViewModel(repository: PreviewShop.repository())) { _, _ in } }
#Preview("Loading") { ShopScreen(model: ShopViewModel(repository: PreviewShop.repository(PreviewShop.loading))) { _, _ in } }
#Preview("Empty") { ShopScreen(model: ShopViewModel(repository: PreviewShop.repository(PreviewShop.empty))) { _, _ in } }
#Preview("Error") { ShopScreen(model: ShopViewModel(repository: PreviewShop.repository(PreviewShop.failed))) { _, _ in } }
