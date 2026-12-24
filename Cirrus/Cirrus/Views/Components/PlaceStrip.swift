import SkyEngine
import SwiftUI

/// One place as a strip of its own sky. The picture is printed once, and again when a quarter of an hour has gone by.
struct PlaceStrip: View {
    var row: PlaceRow
    var now: Date
    var degrees: Int?
    var clock: String
    var sentence: String
    var isArranging: Bool

    @State private var strip: SkyStrip?
    @State private var width: CGFloat = 393
    @Environment(\.studio) private var studio
    @Environment(\.displayScale) private var displayScale
    @Environment(\.dynamicTypeSize) private var typeSize

    static func height(_ typeSize: DynamicTypeSize) -> CGFloat { typeSize > .accessibility2 ? 420 : typeSize.isAccessibilitySize ? 330 : typeSize > .xLarge ? 196 : 152 }

    private struct Subject: Equatable {
        var place: Place.ID
        var quarter: Int
        var conditions: Conditions?
        var width: CGFloat
        var height: CGFloat
    }

    var body: some View {
        let height = Self.height(typeSize), ink = strip.map { Ink(over: $0.shade.range(in: areas), current: nil) } ?? Ink(isLight: true)
        ZStack(alignment: .topLeading) {
            Ink.night
            if let strip {
                Image(decorative: strip.image, scale: 1).resizable().interpolation(.high).id(ObjectIdentifier(strip.image)).transition(.opacity)
                // Only as dark as the words need, and only behind them.
                LinearGradient(stops: typeSize.isAccessibilitySize ? [.init(color: .black, location: 0)] : [.init(color: .black, location: 0), .init(color: .black, location: 0.50), .init(color: .clear, location: 0.86)], startPoint: .leading, endPoint: .trailing).opacity(ink.filter)
            }
            words.environment(\.ink, ink).foregroundStyle(ink.color)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipped()
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .task(id: Subject(place: row.id, quarter: Int(now.timeIntervalSince1970 / 900), conditions: row.forecast?.at(now), width: width, height: height)) { await draw(height) }
    }

    /// Where the words are, in shares of the strip.
    private var areas: [CGRect] {
        typeSize.isAccessibilitySize ? [CGRect(x: 0, y: 0, width: 1, height: 1)] : [CGRect(x: 0, y: 0.08, width: 0.50, height: 0.84)]
    }

    private func draw(_ height: CGFloat) async {
        guard let studio, width > 0 else { return }
        guard let conditions = row.forecast?.at(now) ?? (row.weather == .failed ? .lost : nil) else {
            strip = nil
            return
        }
        let moment = SkyDirector.moment(at: now, place: row.place, conditions: conditions), size = CGSize(width: width * min(displayScale, 2.5), height: height * min(displayScale, 2.5))
        func print() async {
            let made = await studio.strip(moment, size: size, isSnow: conditions.fall == .snow)
            if !Task.isCancelled { withAnimation(.easeInOut(duration: 0.5)) { strip = made } }
        }
        // Listening begins before the first print, so a cloud finished in between is not missed.
        let arrivals = await studio.arrivals(), kinds = Set(moment.clouds.map(\.kind))
        await print()
        for await kind in arrivals where kinds.contains(kind) { await print() }
    }

    /// All on the left, so that the right side belongs to the cloud.
    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                Text(row.place.name).typeStyle(.heading).lineLimit(2).minimumScaleFactor(0.7)
                Text(clock).typeStyle(.caption).monospacedDigit()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.place.name).typeStyle(.heading).lineLimit(1)
                    Text(clock).typeStyle(.caption).monospacedDigit().lineLimit(1).fixedSize()
                }
            }
            weather
        }
        .padding(.horizontal, Metrics.margin)
        .frame(maxHeight: .infinity)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 270, alignment: .leading)
    }

    @ViewBuilder
    private var weather: some View {
        switch row.weather {
        case .waiting:
            BarText("20°", style: .place)
            BarText("Some cloud, dry all day", style: .caption)
        case .failed:
            Text(sentence).typeStyle(.caption).padding(.top, 6)
            if !isArranging { Text("Try again").typeStyle(.button).underline().padding(.top, 10) }
        case .ready:
            // Hung out a little, so that the thin figure lines up with the words.
            if let degrees { Text(Remarks.degrees(degrees)).typeStyle(.place).monospacedDigit().fixedSize().padding(.leading, -2).padding(.vertical, -3) }
            Text(sentence).typeStyle(.caption).lineLimit(typeSize.isAccessibilitySize ? 3 : 2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 190, alignment: .leading)
        }
    }
}
