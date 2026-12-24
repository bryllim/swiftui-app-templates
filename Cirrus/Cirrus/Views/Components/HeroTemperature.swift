import SwiftUI

/// The temperature, thin and very large. The degree sign hangs outside, so that it is the figures that line up with
/// the words below them, and it is drawn smaller and heavier than the font's own to look equally thin.
struct HeroTemperature: View {
    var degrees: Int

    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 140

    var body: some View {
        let shown = min(size, 168)
        HStack(alignment: .top, spacing: 0) {
            Text(verbatim: degrees < 0 ? "\u{2212}\(-degrees)" : "\(degrees)").typeStyle(.reading)
            Circle()
                .strokeBorder(lineWidth: shown * 0.029)
                .frame(width: shown * 0.145, height: shown * 0.145)
                // Level with the tops of the figures.
                .padding(.top, shown * 0.262)
                .padding(.leading, shown * 0.052)
        }
        .lineLimit(1)
        // Thin figures carry a wide side bearing at this size; pull it back so their edge meets the margin.
        .padding(.leading, -shown * 0.055)
        .frame(height: shown * 0.98)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(degrees) degrees")
    }
}
