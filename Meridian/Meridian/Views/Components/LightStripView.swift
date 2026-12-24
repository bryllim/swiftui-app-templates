import SwiftUI

/// A stretch of time as a band of day and night between two clocks. On a journey a finger along it shows
/// both times and turns the globe; for anything else it is the day the thing happens on.
struct LightStripView: View {
    var strip: LightStrip
    var wording: Wording
    var isNext: Bool
    /// Where the finger is, on a journey.
    var share: Binding<Double>?
    var reading: (from: ClockText, to: ClockText, isDark: Bool)?
    var ends: (String, String)

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    private static var band: CGFloat { 40 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if share != nil { clocks.accessibilityHidden(true).padding(.bottom, 2) }
            GeometryReader { proxy in drawing(width: proxy.size.width) }
                .frame(height: 22 + Self.band + (strip.farHours.isEmpty ? 0 : 22))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(share == nil ? "The daylight that day" : "The daylight on the way")
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { direction in
            guard let share else { return }
            share.wrappedValue = min(max(share.wrappedValue + (direction == .increment ? 0.1 : -0.1), 0), 1)
        }
    }

    private var spoken: String {
        guard share != nil, let reading else { return "" }
        return "\(reading.from.spoken) in \(ends.0), \(reading.to.spoken) in \(ends.1), \(reading.isDark ? "dark" : "daylight")"
    }

    /// Both times at the finger, one at each side, where they stay put while the finger moves.
    @ViewBuilder
    private var clocks: some View {
        if let reading {
            let isLarge = typeSize.isAccessibilitySize
            HStack(alignment: .top) {
                (isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                    ClockLabel(time: reading.from, style: .bodyStrong)
                    Text(ends.0).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                Spacer(minLength: 8)
                if !strip.farHours.isEmpty {
                    // The time stays at the outer edge, over the end it belongs to.
                    (isLarge ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                        if !isLarge { Text(ends.1).textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
                        ClockLabel(time: reading.to, style: .bodyStrong)
                        if isLarge { Text(ends.1).textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
                    }
                }
            }
            .foregroundStyle(palette.text.color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    private func drawing(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                let top: CGFloat = 22
                let stops = strip.light.enumerated().map { index, light in
                    Gradient.Stop(color: palette.nightBand.mixed(with: palette.dayBand, by: light).color, location: Double(index) / Double(max(strip.light.count - 1, 1)))
                }
                context.fill(Path(CGRect(x: 0, y: top, width: size.width, height: Self.band)), with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                // The item itself, when it is only part of the day.
                if share == nil {
                    let bar = CGRect(x: strip.span.lowerBound * size.width, y: top + Self.band / 2 - 3, width: max((strip.span.upperBound - strip.span.lowerBound) * size.width, 3), height: 6)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color((isNext ? palette.sign : palette.text).color))
                }
                scale(&context, strip.hours, edge: top, down: 1, words: top - 5, anchor: .bottom, width: size.width)
                if !strip.farHours.isEmpty { scale(&context, strip.farHours, edge: top + Self.band, down: -1, words: top + Self.band + 5, anchor: .top, width: size.width) }
            }
            if let share {
                Rectangle().fill(palette.text.color).frame(width: 2, height: Self.band + 10)
                    .overlay(alignment: .top) { Circle().fill(palette.text.color).frame(width: 9, height: 9).offset(y: -4) }
                    .offset(x: share.wrappedValue * width - 1, y: 17)
            }
        }
        .contentShape(.rect)
        .onSidewaysDrag { drag in
            guard let share else { return }
            let next = min(max(drag.location.x / width, 0), 1), hours = strip.end.timeIntervalSince(strip.start) / 3_600
            if Int(next * hours) != Int(share.wrappedValue * hours) { haptics?.tick() }
            share.wrappedValue = next
        }
    }

    private func scale(_ context: inout GraphicsContext, _ hours: [LightStrip.Hour], edge: CGFloat, down: CGFloat, words: CGFloat, anchor: UnitPoint, width: CGFloat) {
        for hour in hours {
            let x = hour.share * width, isLong = hour.hour % 6 == 0, length: CGFloat = isLong ? 11 : 5.5
            context.fill(Path(CGRect(x: x - 0.5, y: down > 0 ? edge : edge - length, width: 1, height: length)), with: .color(palette.text.opacity(isLong ? 0.8 : 0.45).color))
            guard isLong, x > 12, x < width - 12 else { continue }
            context.draw(Text(wording.hour(hour.hour)).font(Font(Typeface.regular.font(size: 13))).foregroundStyle(palette.textQuiet.color), at: CGPoint(x: x, y: words), anchor: anchor)
        }
    }
}
