import SkyEngine
import SwiftUI

extension Portrait.Mood {
    /// How the cloud looks on a day of this weather.
    init(_ matter: Conditions.Matter) {
        self = switch matter {
        case .clear: .clear
        case .some, .broken, .cloud: .fair
        case .rain, .snow: .raining
        case .storm: .storm
        case .fog: .lost
        }
    }
}

/// Ten days, each a line from its lowest to its highest temperature on one shared scale. A tap goes to that day.
struct DaysList: View {
    var days: [DaySummary]
    var shown: Date
    var now: Date
    var remarks: Remarks
    var pick: (Date) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var figure: CGFloat = 34

    private var low: Double { days.map(\.low).min() ?? 0 }
    private var high: Double { max(days.map(\.high).max() ?? 1, low + 1) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(days) { day in
                Button { pick(day.date) } label: { typeSize.isAccessibilitySize ? AnyView(tall(day)) : AnyView(row(day)) }
                    .buttonStyle(PressStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(isShown(day) ? [.isButton, .isSelected] : .isButton)
                    .accessibilityLabel(spoken(day))
                    .accessibilityHint("Shows this day in the window")
            }
        }
    }

    private func name(_ day: DaySummary) -> String { remarks.wording.startOfDay(now) == day.date ? "Today" : remarks.wording.shortDay(day.date) }
    private func isShown(_ day: DaySummary) -> Bool { remarks.wording.startOfDay(shown) == day.date }

    private func row(_ day: DaySummary) -> some View {
        HStack(spacing: 0) {
            title(day).frame(width: 58, alignment: .leading)
            CloudMark(mood: .init(day.matter), width: 34).allowsHitTesting(false).frame(width: 40)
            Text(day.chance >= 0.3 ? Remarks.chance(day.chance) : "").typeStyle(.small).monospacedDigit().opacity(Ink.quiet).frame(width: 40, alignment: .center)
            Text(remarks.degrees(day.low)).typeStyle(.body).monospacedDigit().opacity(Ink.quiet).frame(width: min(figure, 60), alignment: .trailing)
            range(day).padding(.horizontal, 12)
            Text(remarks.degrees(day.high)).typeStyle(.body).monospacedDigit().frame(width: min(figure, 60), alignment: .trailing)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(minHeight: 46)
        .contentShape(.rect)
    }

    /// Large type gets the line to itself.
    private func tall(_ day: DaySummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                title(day)
                Spacer()
                CloudMark(mood: .init(day.matter), width: 56).allowsHitTesting(false)
            }
            HStack {
                Text(remarks.degrees(day.low)).opacity(Ink.quiet)
                Spacer()
                if day.chance >= 0.3 { Text(Remarks.chance(day.chance)).opacity(Ink.quiet) }
                Spacer()
                Text(remarks.degrees(day.high))
            }
            .typeStyle(.body)
            range(day).frame(height: 8)
        }
        .padding(.vertical, 16)
        .contentShape(.rect)
    }

    private func title(_ day: DaySummary) -> some View {
        Text(name(day)).typeStyle(isShown(day) ? .button : .body)
    }

    private func range(_ day: DaySummary) -> some View {
        GeometryReader { geometry in
            let w = geometry.size.width, a = w * (day.low - low) / (high - low), b = w * (day.high - low) / (high - low)
            ZStack(alignment: .leading) {
                Rectangle().frame(height: 1).opacity(0.20)
                Capsule().fill(LinearGradient(colors: [Ink.light.opacity(0.55), Ink.light], startPoint: .leading, endPoint: .trailing)).frame(width: max(b - a, 3), height: 2).offset(x: a)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func spoken(_ day: DaySummary) -> String {
        let weather = switch day.matter {
        case .storm: "thunder and rain"
        case .snow: "snow"
        case .rain: "rain"
        case .fog: "fog"
        case .cloud: "grey"
        case .broken: "broken cloud"
        case .some: "some cloud"
        case .clear: "clear"
        }
        let chance = day.chance >= 0.3 ? ", \(Remarks.chance(day.chance)) chance of rain or snow" : ""
        return "\(name(day) == "Today" ? "Today" : remarks.wording.weekday(day.date)), \(weather), \(remarks.units.temperature.degrees(day.low)) to \(remarks.units.temperature.degrees(day.high)) degrees\(chance)"
    }
}
