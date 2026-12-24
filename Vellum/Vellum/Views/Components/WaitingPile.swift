import SwiftUI

/// The pile before the journal has been read: blank sheets the size the real ones will be.
struct WaitingPile: View {
    @ScaledMetric(relativeTo: .title3) private var band = SheetStack.band
    @ScaledMetric(relativeTo: .title) private var largeBand = SheetStack.largeBand

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { index in
                let room = index == 0 ? largeBand : band
                ZStack(alignment: .top) {
                    SheetSurface().frame(height: room + band - 9)
                    VStack(alignment: .leading, spacing: Space.snug) {
                        PlaceholderLines([0.24], .caption)
                        PlaceholderLines(index == 0 ? [0.94, 0.80, 0.52] : [0.86], index == 0 ? .headline : .line)
                    }
                    .padding(.horizontal, Space.margin - Space.gutter + 4)
                    .padding(.top, 24)
                }
                .frame(height: room, alignment: .top)
                .opacity(1 - Double(index) * 0.22)
            }
        }
        .padding(.horizontal, Space.gutter)
    }
}
