import SwiftUI

/// One page of the lookbook: a single object as large as the page allows, a caption, a price and a number.
struct LookPage: View {
    let product: Product
    let variant: Variant
    let number: Int
    let count: Int
    let insets: EdgeInsets
    let open: OpenProduct
    @State private var box = FrameBox()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button { open(ItemKey(productID: product.id, variantID: variant.id), box.object) } label: {
            GeometryReader { proxy in
                let page = proxy.size
                VStack(spacing: 0) {
                    GeometryReader { above in
                        let presence = product.form.presence
                        ProductPicture(product: product, variant: variant, box: box)
                            // Large type takes its room from the object, never the other way round.
                            .frame(width: (page.width - 56) * presence, height: max(min(page.height * 0.54, above.size.height - insets.top - 60), 80) * presence)
                            .visualEffect { [reduceMotion] content, geometry in
                                // The object lags a little behind the page, which is all it takes to feel nearer than the words.
                                content.offset(y: reduceMotion ? 0 : (geometry.frame(in: .scrollView).maxY - page.height * 0.69) * -0.05)
                            }
                            // Every object stands at the same height on its page, so the floor stays put as the pages turn.
                            .padding(.bottom, max(above.size.height - page.height * 0.69, 16))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    caption.padding(.horizontal, 20).padding(.bottom, insets.bottom + 34)
                }
                .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(product.spoken)
        .accessibilityValue("\(number) of \(count)")
        .accessibilityAddTraits(.isButton)
    }

    private var caption: some View {
        HStack(alignment: .lastTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(number)/\(count)").type(.figure).foregroundStyle(.typeSoft).padding(.bottom, 8)
                Text(product.name).type(.label).foregroundStyle(.type)
                Text(product.kind).type(.label).foregroundStyle(.typeSoft)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Text(product.price.tag).type(.figure).foregroundStyle(.type)
        }
    }
}

/// Pages stop one at a time through the lookbook. Past the last one, the page scrolls freely.
struct LookbookPaging: ScrollTargetBehavior {
    let pages: Int
    let height: Double

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let last = Double(pages) * height
        guard height > 1, target.rect.minY < last, context.originalTarget.rect.minY <= last + 1 else {
            // Coming back up out of the index stops at its top before it turns a page.
            if target.rect.minY < last { target.rect.origin.y = last }
            return
        }
        let from = (context.originalTarget.rect.minY / height).rounded()
        let wanted = (target.rect.minY / height).rounded()
        target.rect.origin.y = min(max(wanted, from - 1), from + 1) * height
    }
}

/// The categories as one line of very large words.
struct CategoryWords: View {
    let chosen: Category?
    let count: (Category?) -> Int
    let choose: (Category?) -> Void
    @Environment(\.motion) private var motion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 20) {
                    word("Everything", nil)
                    ForEach(Category.allCases) { word($0.name, $0) }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .onChange(of: chosen) { _, category in
                withAnimation(motion(Motion.settle)) { proxy.scrollTo(category?.rawValue ?? "all", anchor: .center) }
            }
            .onAppear { if let chosen { proxy.scrollTo(chosen.rawValue, anchor: .center) } }
        }
    }

    private func word(_ title: String, _ category: Category?) -> some View {
        let isChosen = chosen == category
        return Button {
            Haptics.tick()
            choose(category)
        } label: {
            Text(title)
                .type(.word)
                .lineLimit(1)
                .foregroundStyle(Tone.type)
                // Type this large stays readable much paler than text could.
                .opacity(isChosen ? 1 : 0.46)
                .frame(minHeight: 60)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(motion(Motion.nudge), value: isChosen)
        .id(category?.rawValue ?? "all")
        .accessibilityLabel("\(title), \(count(category)) products")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// Two uneven columns on a bare page. Large things are drawn larger than small ones, though not to scale.
struct ObjectIndex: View {
    let products: [Product]
    let open: OpenProduct
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            LazyVStack(alignment: .leading, spacing: 56) { ForEach(products) { IndexItem(product: $0, open: open) } }.padding(.horizontal, 20)
        } else {
            HStack(alignment: .top, spacing: 20) {
                column(0)
                column(1).padding(.top, products.count > 1 ? 96 : 0)
            }
            .padding(.horizontal, 20)
        }
    }

    private func column(_ side: Int) -> some View {
        LazyVStack(alignment: .leading, spacing: 64) {
            ForEach(Array(products.enumerated()).filter { $0.offset % 2 == side }, id: \.element.id) { IndexItem(product: $0.element, open: open) }
        }
    }
}

private struct IndexItem: View {
    let product: Product
    let open: OpenProduct
    @State private var box = FrameBox()

    var body: some View {
        if let variant = product.leading {
            Button { open(ItemKey(productID: product.id, variantID: variant.id), box.object) } label: {
                VStack(alignment: .leading, spacing: 26) {
                    ProductPicture(product: product, variant: variant, box: box)
                        .frame(width: size.width, height: size.height)
                        .frame(maxWidth: .infinity)
                    ProductCaption(product: product)
                }
                .contentShape(.rect)
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(product.spoken)
            .accessibilityAddTraits(.isButton)
        }
    }

    /// The longest side grows with the square root, near enough, of the real one.
    private var size: CGSize {
        let width = Double(product.size.width), height = Double(product.size.height), longest = max(width, height, 1)
        let drawn = min(92 * pow(longest / 100, 0.52), 208), scale = min(drawn / longest, 158 / width)
        return CGSize(width: width * scale, height: height * scale * 1.08)
    }
}

#Preview("Index") { ScrollView { ObjectIndex(products: Catalogue.seed.products) { _, _ in } }.background(.ground) }
