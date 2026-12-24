import SwiftUI

/// Everything under the first view of a product: the maker's note, then plain facts between hairlines.
struct ProductDetails: View {
    let product: Product

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(product.note).type(.heading).fixedSize(horizontal: false, vertical: true)
            Text("\(product.maker.name), \(product.maker.craft.lowercased()) in \(product.maker.place)")
                .type(.label)
                .foregroundStyle(.typeSoft)
                .padding(.top, 14)
                .padding(.bottom, 44)
            fact("Material", product.material)
            fact("Size", "\(Dimensions.centimetres(product.size.width)) wide, \(Dimensions.centimetres(product.size.height)) high, \(Dimensions.centimetres(product.size.depth)) deep")
            fact("Weight", product.size.weightText)
            fact("Care", product.care)
            fact("Batch", "\(product.batch) made, \(product.stock) left")
            Hairline()
        }
        .foregroundStyle(.type)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
    }

    private func fact(_ label: String, _ text: String) -> some View {
        VStack(spacing: 0) {
            Hairline()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(label).type(.label).foregroundStyle(.typeSoft).frame(width: 92, alignment: .leading)
                    Text(text).type(.label).frame(minWidth: 180, maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).type(.label).foregroundStyle(.typeSoft)
                    Text(text).type(.label)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Details") {
    ScrollView { ProductDetails(product: Catalogue.seed.products[0]) }.background(.ground)
}
