import SwiftUI

/// The time ruler: hours slide under a fixed mark. Rain shows as strokes hanging below the hours it falls in, the
/// harder the longer, so a shower can be seen coming before it is reached.
///
/// The marks are drawn once, in pieces six hours long, and a drag only slides the pieces along.
struct TimeRuler: View {
    var time: Date
    var now: Date
    var forecast: Forecast
    var suns: [SunTimes]
    var wording: Wording

    @Environment(\.ink) private var ink

    @ScaledMetric(relativeTo: .caption2) private var label: CGFloat = 12

    /// The marks, and the names of the hours under them at whatever size they are read.
    static func height(label: CGFloat) -> CGFloat { 52 + min(label, 30) * 1.15 }
    private static let hours = 6.0

    var body: some View {
        GeometryReader { geometry in
            let hour = Metrics.hour, middle = geometry.size.width / 2, long = Self.hours * 3600
            let first = Int(((time.timeIntervalSince(forecast.start) - Double(middle / hour) * 3600) / long).rounded(.down)) - 1
            let count = Int((geometry.size.width / hour / Self.hours).rounded(.up)) + 2
            ZStack(alignment: .topLeading) {
                ForEach(first..<first + count, id: \.self) { index in
                    let start = forecast.start.addingTimeInterval(Double(index) * long)
                    RulerPiece(start: start, hours: Self.hours, forecast: forecast, suns: suns, wording: wording, label: min(label, 30))
                        .equatable()
                        .offset(x: middle + CGFloat(start.timeIntervalSince(time) / 3600) * hour)
                }
                if abs(now.timeIntervalSince(time)) > 60 {
                    Circle().frame(width: 5, height: 5).offset(x: middle + CGFloat(now.timeIntervalSince(time) / 3600) * hour - 2.5, y: 2)
                }
            }
        }
        .foregroundStyle(ink.color)
        .frame(height: Self.height(label: label))
        .overlay(alignment: .top) {
            Capsule().fill(ink.color).frame(width: 2, height: 34).offset(y: 2)
        }
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .accessibilityHidden(true)
    }
}

/// Six hours of marks, with the names of the hours and any sunrise or sunset among them.
private struct RulerPiece: View, @preconcurrency Equatable {
    var start: Date
    var hours: Double
    var forecast: Forecast
    var suns: [SunTimes]
    var wording: Wording
    var label: CGFloat

    private static let top: CGFloat = 8

    static func == (a: RulerPiece, b: RulerPiece) -> Bool {
        a.start == b.start && a.forecast.updated == b.forecast.updated && a.forecast.place == b.forecast.place && a.suns.count == b.suns.count && a.wording == b.wording && a.label == b.label
    }

    private struct Mark {
        var date: Date
        var length: CGFloat
        var isMain: Bool
        var isMidnight: Bool
    }

    private var marks: [Mark] {
        (0..<Int(hours * 4)).compactMap { step in
            let date = start.addingTimeInterval(Double(step) * 900)
            guard date >= forecast.start, date <= forecast.end else { return nil }
            // Counted on the place's own clock, which may be half an hour off everyone else's.
            let local = Int(date.timeIntervalSince1970) + wording.zone.secondsFromGMT(for: date)
            let isHour = local % 3600 == 0, hourOfDay = (local / 3600 % 24 + 24) % 24, rain = forecast.at(date)?.rain ?? 0
            guard isHour || rain > 0.1 else { return nil }
            let isMain = isHour && hourOfDay % 3 == 0, base: CGFloat = isMain ? 13 : isHour ? 7 : 0
            return Mark(date: date, length: base + (rain > 0.1 ? 5 + 17 * CGFloat(1 - exp(-rain / 3)) : 0), isMain: isMain, isMidnight: isHour && hourOfDay == 0)
        }
    }

    private func x(_ date: Date) -> CGFloat { CGFloat(date.timeIntervalSince(start) / 3600) * Metrics.hour }

    var body: some View {
        let marks = marks
        ZStack(alignment: .topLeading) {
            lines(marks.filter { !$0.isMain }).fill().opacity(0.6)
            lines(marks.filter(\.isMain)).fill().opacity(0.95)
            ForEach(marks.filter(\.isMain), id: \.date) { mark in
                Text(mark.isMidnight ? wording.shortDay(mark.date) : wording.hour(mark.date))
                    .font(FontBook.font(size: label, weight: mark.isMidnight ? 640 : 460))
                    .fixedSize()
                    .position(x: x(mark.date), y: TimeRuler.height(label: label) - 2 - label * 0.55)
            }
            ForEach(suns.flatMap { [($0.rise, true), ($0.set, false)] }.compactMap { date, isRise in date.map { ($0, isRise) } }.filter { $0.0 >= start && x($0.0) < CGFloat(hours) * Metrics.hour }, id: \.0) { date, isRise in
                Self.sun(at: CGPoint(x: x(date), y: Self.top - 2), isRise: isRise).fill()
            }
        }
        .frame(width: CGFloat(hours) * Metrics.hour, height: TimeRuler.height(label: label), alignment: .topLeading)
    }

    private func lines(_ marks: [Mark]) -> Path {
        Path { path in
            for mark in marks { path.addRoundedRect(in: CGRect(x: x(mark.date) - 0.5, y: Self.top, width: 1, height: mark.length), cornerSize: CGSize(width: 0.5, height: 0.5)) }
        }
    }

    /// Half a disc: standing on the line for sunrise, hanging from it for sunset.
    private static func sun(at point: CGPoint, isRise: Bool) -> Path {
        Path { path in
            path.addArc(center: CGPoint(x: point.x, y: point.y - (isRise ? 0 : 3.5)), radius: 3.5, startAngle: .degrees(isRise ? 180 : 0), endAngle: .degrees(isRise ? 360 : 180), clockwise: false)
            path.closeSubpath()
        }
    }
}
