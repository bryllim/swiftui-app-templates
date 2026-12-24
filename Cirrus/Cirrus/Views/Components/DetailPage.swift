import SkyEngine
import SwiftUI

/// What lies under the window: the hours and days ahead, wind, sun, moon and air, each as one drawing under the
/// sentence that says what it means. Everything is white on deep water, whatever the sky above is doing.
struct DetailPage: View, @preconcurrency Equatable {
    var almanac: Almanac
    var remarks: Remarks
    var now: Date
    /// Goes to a day.
    var pick: (Date) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func == (a: DetailPage, b: DetailPage) -> Bool { a.almanac == b.almanac && a.remarks == b.remarks && a.now == b.now }

    var body: some View {
        VStack(alignment: .leading, spacing: 58) {
            section(remarks.hours(almanac)) { HoursLine(hours: almanac.hours, remarks: remarks) }
            section(remarks.minutes(almanac)) { MinuteHairs(minutes: almanac.minutes, remarks: remarks) }
            section(remarks.days(almanac)) { DaysList(days: almanac.days, shown: almanac.date, now: now, remarks: remarks, pick: pick) }
            section(remarks.wind(almanac)) {
                WindView(wind: .init(speed: almanac.conditions.wind, from: almanac.conditions.windFrom, isStill: reduceMotion))
                    .frame(height: 190)
                    .mask { SoftEdges() }
                    .padding(.horizontal, -Metrics.margin)
                    .accessibilityHidden(true)
            }
            section(remarks.sun(almanac)) { SunPath(almanac: almanac, remarks: remarks) }
            VStack(alignment: .leading, spacing: 34) {
                measure(remarks.ultraviolet(almanac), "UV \(Int(almanac.ultraviolet.rounded()))", almanac.ultraviolet / 11)
                measure(remarks.humidity(almanac), "\(Remarks.percent(almanac.conditions.humidity)) humidity", almanac.conditions.humidity)
                measure(remarks.pressure(almanac), remarks.pressure(almanac.conditions.pressure), (almanac.conditions.pressure - 980) / 60)
                measure(remarks.visibility(almanac), remarks.distance(almanac.conditions.visibility), sqrt(almanac.conditions.visibility / 30))
            }
        }
        .padding(.horizontal, Metrics.margin)
        .foregroundStyle(Ink.light)
        .environment(\.ink, Ink(isLight: true))
        .environment(\.colorScheme, .dark)
    }

    private func section(_ sentence: String, @ViewBuilder drawing: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(sentence).typeStyle(.sentence).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 330, alignment: .leading).accessibilityAddTraits(.isHeader)
            drawing()
        }
    }

    private func measure(_ sentence: String, _ value: String, _ share: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(sentence).typeStyle(.body)
                Text(value).typeStyle(.caption).monospacedDigit().opacity(Ink.quiet)
            }
            .fixedSize(horizontal: false, vertical: true)
            ScaleLine(share: share)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Thins a drawing out towards all four sides, so that it has no frame.
struct SoftEdges: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18), .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.24), .init(color: .black, location: 0.76), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            }
    }
}

/// A hairline with the present value marked on it.
struct ScaleLine: View {
    var share: Double

    var body: some View {
        GeometryReader { geometry in
            let x = geometry.size.width * min(max(share, 0), 1)
            ZStack(alignment: .leading) {
                Rectangle().frame(height: 1).opacity(0.26)
                Rectangle().frame(width: x, height: 1.5)
                Circle().frame(width: 7, height: 7).offset(x: x - 3.5)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
