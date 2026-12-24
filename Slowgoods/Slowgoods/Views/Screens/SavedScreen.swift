import SwiftUI

/// Saved things, stood side by side on one floor at their true sizes, with the particulars listed below.
struct SavedScreen: View {
    let model: SavedViewModel
    let open: OpenProduct
    let browse: () -> Void
    @Environment(\.motion) private var motion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch model.state {
                case .loading:
                    ScreenTitle(title: "Saved")
                    contents(StandIn.saved).standIn("Loading saved items")
                case .empty:
                    StatePanel(mood: .empty, title: "Nothing saved", message: "Save something from its page and it will be kept here.", actionTitle: "Go to the shop", action: browse)
                case .failed(let fault):
                    StatePanel(fault: fault, about: "your saved items") { Task { await model.load() } }
                case .loaded(let rows):
                    ScreenTitle(title: "Saved")
                    contents(rows)
                }
            }
            .animation(motion(Motion.settle), value: model.state.value?.map(\.id))
        }
        .scrollIndicators(.hidden)
        .background(.ground)
        .task { await model.load() }
    }

    private func contents(_ rows: [SavedViewModel.Row]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LineUp(rows: rows, open: open)
            list(rows)
        }
    }

    private func list(_ rows: [SavedViewModel.Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                Hairline()
                SavedRow(row: row) { open(row.key, .zero) } remove: {
                    Haptics.tap()
                    Task { await model.toggle(row.key) }
                }
                .transition(.opacity)
            }
            Hairline()
        }
        .padding(.horizontal, 20)
        .padding(.top, 40)
        .padding(.bottom, 56)
    }
}

/// Everything here shares one scale, so a mug beside a stool looks as it would in a room.
private struct LineUp: View {
    let rows: [SavedViewModel.Row]
    let open: OpenProduct
    @Environment(\.motion) private var motion

    private static let height = 236.0
    /// Points for each millimetre, at most. A mug on its own should not be drawn the size of a bucket.
    private static let largest = 1.05

    var body: some View {
        let tallest = Double(rows.map(\.product.size.height).max() ?? 1), scale = min(Self.height / tallest, Self.largest)
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(rows) { row in
                    Standing(row: row, scale: scale, open: open).transition(motion.isReduced ? .opacity : .blurFade)
                }
            }
            .padding(.horizontal, 24)
            // Room for the shadows, which fall further than the objects.
            .padding(.vertical, 28)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .padding(.vertical, -20)
    }
}

private struct Standing: View {
    let row: SavedViewModel.Row
    let scale: Double
    let open: OpenProduct
    @State private var box = FrameBox()

    var body: some View {
        let size = row.product.size
        Button { open(row.key, box.object) } label: {
            VStack(spacing: 18) {
                ProductPicture(product: row.product, variant: row.variant, box: box)
                    .frame(width: Double(size.width) * scale, height: Double(size.height) * scale)
                Text(Dimensions.centimetres(size.height)).type(.figure).foregroundStyle(.typeSoft).fixedSize()
            }
            .contentShape(.rect)
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Open \(row.product.name), \(Dimensions.centimetres(size.height)) high")
        .accessibilityAddTraits(.isButton)
    }
}

private struct SavedRow: View {
    let row: SavedViewModel.Row
    let open: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: open) {
                LedgerRow(label: row.product.name, value: row.product.price.tag, note: row.variant.isSoldOut ? "\(row.variant.name), sold out" : row.variant.name)
                    .frame(minHeight: 60)
                    .contentShape(.rect)
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row.product.name), \(row.variant.name), \(row.product.price.tag)\(row.variant.isSoldOut ? ", sold out" : "")")
            .accessibilityAddTraits(.isButton)
            IconButton(.close, label: "Remove \(row.product.name) from saved", action: remove).padding(.trailing, -12)
        }
    }
}

#Preview("Loaded") { SavedScreen(model: SavedViewModel(repository: PreviewShop.repository()), open: { _, _ in }, browse: {}) }
#Preview("Loading") { SavedScreen(model: SavedViewModel(repository: PreviewShop.repository(PreviewShop.loading)), open: { _, _ in }, browse: {}) }
#Preview("Empty") { SavedScreen(model: SavedViewModel(repository: PreviewShop.repository(PreviewShop.empty)), open: { _, _ in }, browse: {}) }
#Preview("Error") { SavedScreen(model: SavedViewModel(repository: PreviewShop.repository(PreviewShop.failed)), open: { _, _ in }, browse: {}) }
