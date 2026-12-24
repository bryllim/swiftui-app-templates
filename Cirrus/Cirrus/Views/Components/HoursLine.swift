import SwiftUI

/// The next twenty-four hours: warmth as one fine line, and rain hanging from the hours it falls in, as on the ruler.
struct HoursLine: View {
    var hours: [Almanac.Hour]
    var remarks: Remarks

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .caption2) private var label: CGFloat = 14
    private static let tall: CGFloat = 92, rainy: CGFloat = 26

    private var low: Double { hours.map(\.temperature).min() ?? 0 }
    private var high: Double { hours.map(\.temperature).max() ?? 1 }

    var body: some View {
        let line = min(label, 30)
        GeometryReader { geometry in
            let points = hours.indices.map { point($0, width: geometry.size.width, top: line + 12) }
            let floor = line + 12 + Self.tall + under(line)
            ZStack(alignment: .topLeading) {
                // A little light falls from the line and is gone before it reaches the hours.
                Curve(points: points, floor: floor).fill(LinearGradient(colors: [Ink.light.opacity(0.17), .clear], startPoint: .top, endPoint: .bottom))
                Curve(points: points).stroke(Ink.light, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                Rectangle().frame(height: 1).opacity(0.26).offset(y: floor)
                rain(width: geometry.size.width, floor: floor)
                if let first = points.first { Circle().frame(width: 7, height: 7).position(first) }
                ForEach(peaks, id: \.self) { index in
                    Text(remarks.degrees(hours[index].temperature)).typeStyle(.caption).monospacedDigit().fixedSize()
                        .position(x: min(max(points[index].x, line), geometry.size.width - line), y: points[index].y + (isLow(index) ? line * 0.6 + 9 : -line * 0.6 - 7))
                }
                ForEach(Array(marks(width: geometry.size.width)), id: \.self) { index in
                    Text(remarks.wording.hour(hours[index].date)).typeStyle(.small).fixedSize().opacity(Ink.quiet)
                        .position(x: x(index, geometry.size.width), y: floor + Self.rainy + 14)
                }
            }
        }
        .frame(height: line + 12 + Self.tall + under(line) + Self.rainy + 26)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next 24 hours")
        .accessibilityValue(spoken)
    }

    /// Room under the line for the lowest temperature, whatever the size of the type.
    private func under(_ line: CGFloat) -> CGFloat { line * 1.25 + 16 }

    private func x(_ index: Int, _ width: CGFloat) -> CGFloat { 3.5 + (width - 7) * CGFloat(index) / CGFloat(max(hours.count - 1, 1)) }

    private func point(_ index: Int, width: CGFloat, top: CGFloat) -> CGPoint {
        // A nearly level day is drawn nearly level, instead of being stretched into drama.
        let span = max(high - low, 5), share = (hours[index].temperature - (high + low) / 2) / span + 0.5
        return CGPoint(x: x(index, width), y: top + Self.tall * CGFloat(1 - share))
    }

    private func isLow(_ index: Int) -> Bool { hours[index].temperature == low && low != high }

    /// The warmest and the coldest hour, unless they are too close together to name both.
    private var peaks: [Int] {
        guard let top = hours.firstIndex(where: { $0.temperature == high }), let foot = hours.firstIndex(where: { $0.temperature == low }) else { return [] }
        return abs(top - foot) < 3 ? [top] : [top, foot]
    }

    private func marks(width: CGFloat) -> StrideTo<Int> { stride(from: typeSize.isAccessibilitySize ? 6 : 3, to: hours.count - 2, by: typeSize.isAccessibilitySize ? 12 : 6) }

    private func rain(width: CGFloat, floor: CGFloat) -> some View {
        Path { path in
            for index in hours.indices where hours[index].rain > 0.1 {
                path.move(to: CGPoint(x: x(index, width), y: floor))
                path.addLine(to: CGPoint(x: x(index, width), y: floor + 4 + Self.rainy * 0.8 * CGFloat(1 - exp(-hours[index].rain / 3))))
            }
        }
        .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        .opacity(0.85)
    }

    private var spoken: String {
        stride(from: 0, to: hours.count, by: 3).map { "\(remarks.wording.hour(hours[$0].date)), \(remarks.units.temperature.degrees(hours[$0].temperature)) degrees\(hours[$0].rain > 0.1 ? ", rain" : "")" }.joined(separator: ". ")
    }
}

/// A smooth line through points that never overshoots them. With a floor it is closed, ready to be filled.
struct Curve: Shape {
    var points: [CGPoint]
    var floor: CGFloat?

    func path(in rect: CGRect) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last, points.count > 1 else { return }
            path.move(to: first)
            for i in 1..<points.count {
                let a = points[i - 1], b = points[i], third = (b.x - a.x) / 3
                path.addCurve(to: b, control1: CGPoint(x: a.x + third, y: a.y + slope(i - 1) * third), control2: CGPoint(x: b.x - third, y: b.y - slope(i) * third))
            }
            if let floor {
                path.addLine(to: CGPoint(x: last.x, y: floor))
                path.addLine(to: CGPoint(x: first.x, y: floor))
                path.closeSubpath()
            }
        }
    }

    /// Level at every top and bottom, and in between the gentler of the two sides.
    private func slope(_ i: Int) -> CGFloat {
        guard i > 0, i < points.count - 1 else { return 0 }
        let before = (points[i].y - points[i - 1].y) / max(points[i].x - points[i - 1].x, 0.01), after = (points[i + 1].y - points[i].y) / max(points[i + 1].x - points[i].x, 0.01)
        return before * after <= 0 ? 0 : 2 * before * after / (before + after)
    }
}

/// Rain for each of the next sixty minutes, one hair a minute.
struct MinuteHairs: View {
    var minutes: [Double]
    var remarks: Remarks

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                Path { path in
                    for (i, rain) in minutes.enumerated() {
                        let x = 0.75 + (geometry.size.width - 1.5) * CGFloat(i) / CGFloat(max(minutes.count - 1, 1))
                        path.move(to: CGPoint(x: x, y: 1))
                        // A dry minute is still a minute: a dot on the line.
                        path.addLine(to: CGPoint(x: x, y: 1.6 + (rain > 0.1 ? 6 + 38 * CGFloat(1 - exp(-rain / 3.2)) : 0)))
                    }
                }
                .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .opacity(isDry ? 0.45 : 0.9)
            }
            .frame(height: isDry ? 4 : 46)
            HStack {
                Text("Now")
                Spacer()
                Text("In an hour")
            }
            .typeStyle(.small)
            .opacity(Ink.quiet)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isDry ? "Dry for sixty minutes" : "Most rain at any minute: \(remarks.rain(minutes.max() ?? 0)) an hour")
    }

    private var isDry: Bool { !minutes.contains { $0 > 0.1 } }
}
