import SwiftUI

/// What a tap on a product hands over: which one, and where the object was.
typealias OpenProduct = (ItemKey, CGRect) -> Void

/// A picture of a product that knows where it is, and steps aside while it is open on its own page.
struct ProductPicture: View {
    let product: Product
    let variant: Variant
    let box: FrameBox
    @Environment(\.openItem) private var openItem

    var body: some View {
        ObjectView(product.form, variant.colours, box: box)
            .opacity(openItem == ItemKey(productID: product.id, variantID: variant.id) ? 0 : 1)
    }
}

extension EnvironmentValues {
    /// The item now shown on its own page. Its picture in the shop hides, because it has gone there.
    @Entry var openItem: ItemKey?
}

/// A small picture for a list, always in the same place.
struct Thumbnail: View {
    let form: ObjectForm
    let colours: Colourway

    var body: some View { ObjectView(form, colours).frame(width: 52, height: 52) }
}

/// Name on one line, price or stock on the next. The caption used under every picture.
struct ProductCaption: View {
    let product: Product

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(product.name).type(.label).foregroundStyle(.type)
            Text(product.isSoldOut ? "Sold out" : product.price.tag).type(.figure).foregroundStyle(.typeSoft)
        }
        .multilineTextAlignment(.leading)
    }
}

extension Product {
    /// The object's own width and height, drawn so its longest side fits `side`. Small things are drawn
    /// smaller than large ones, though far from to scale, or a mug would stand as tall as a stool.
    func shelfSize(in side: Double) -> CGSize {
        let width = Double(size.width), height = Double(size.height), longest = max(width, height, 1)
        let drawn = side * min(max(pow(longest / 340, 0.34), 0.6), 1)
        return CGSize(width: drawn * width / longest, height: drawn * height / longest)
    }

    /// One sentence for VoiceOver.
    var spoken: String {
        let stockLine = isSoldOut ? "Sold out" : stock <= 4 ? "\(stock) left" : ""
        return [name, kind, "by \(maker.name)", price.tag, stockLine].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
