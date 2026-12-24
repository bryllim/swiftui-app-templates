import SwiftUI

/// Search results as the objects themselves. Everything starts out small and close together; as words take
/// objects away, the ones that are left move up and grow.
struct ObjectWall: View {
    struct Item: Identifiable, Equatable {
        let product: Product
        let variant: Variant
        var id: String { product.id }
    }

    let items: [Item]
    let open: OpenProduct
    @State private var width = 353.0
    @Environment(\.motion) private var motion
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let gap = 16.0

    var body: some View {
        let columns = columns, side = (width - Self.gap * Double(columns - 1)) / Double(columns)
        Columns(count: columns, gap: Self.gap, rowGap: columns == 3 ? 30 : 44) {
            ForEach(items) { item in
                WallItem(item: item, side: columns == 1 ? min(side, 232) : side, isTerse: columns == 3, open: open)
                    .transition(motion.isReduced ? .opacity : .blurFade)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
        .animation(motion(Motion.settle), value: items.map(\.id))
    }

    private var columns: Int {
        if typeSize.isAccessibilitySize || items.count == 1 { return 1 }
        return items.count > 8 && typeSize <= .xxLarge ? 3 : 2
    }
}

private struct WallItem: View {
    let item: ObjectWall.Item
    let side: Double
    /// Only the name, where there is no room for more.
    let isTerse: Bool
    let open: OpenProduct
    @State private var box = FrameBox()

    /// Pictures are taken at one size and scaled, so growing costs nothing.
    private static let taken = 176.0

    var body: some View {
        let product = item.product, size = product.shelfSize(in: Self.taken)
        Button { open(ItemKey(productID: product.id, variantID: item.variant.id), box.object) } label: {
            VStack(alignment: .leading, spacing: isTerse ? 14 : 18) {
                ProductPicture(product: product, variant: item.variant, box: box)
                    .frame(width: size.width, height: size.height)
                    .frame(width: Self.taken, height: Self.taken, alignment: .bottom)
                    .scaleEffect(side / Self.taken)
                    .frame(width: side, height: side)
                    .frame(maxWidth: .infinity)
                if isTerse {
                    Text(product.name).type(.label).foregroundStyle(.type).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ProductCaption(product: product)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(product.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// Equal columns, each row as tall as its tallest. A grid view would jump when the number of columns changes; this moves.
private struct Columns: Layout {
    let count: Int
    let gap: Double
    let rowGap: Double

    private func rows(_ subviews: Subviews, _ column: Double) -> [Double] {
        stride(from: 0, to: subviews.count, by: count).map { start in
            (start..<min(start + count, subviews.count)).map { subviews[$0].sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
        }
    }

    private func column(_ width: Double) -> Double { (width - gap * Double(count - 1)) / Double(count) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width, rows = rows(subviews, column(width))
        return CGSize(width: width, height: rows.reduce(0, +) + rowGap * Double(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = column(bounds.width)
        var y = bounds.minY
        for (row, height) in rows(subviews, column).enumerated() {
            for index in row * count..<min((row + 1) * count, subviews.count) {
                let x = bounds.minX + Double(index % count) * (column + gap)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: column, height: height))
            }
            y += height + rowGap
        }
    }
}

#Preview("Wall") {
    ScrollView {
        ObjectWall(items: Catalogue.seed.products.compactMap { product in product.leading.map { .init(product: product, variant: $0) } }) { _, _ in }.padding(20)
    }
    .background(.ground)
}
