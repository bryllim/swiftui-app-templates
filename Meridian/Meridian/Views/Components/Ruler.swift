import SwiftUI

/// One line on a ruler.
struct RulerMark {
    var at: Double
    /// 0 for the smallest, 2 for the largest.
    var size: Int
    var label: String?
}

/// A long scale that runs under a fixed index. Drag it to choose a time or a day; it coasts, then stops on a line.
struct Ruler: View {
    @Binding var value: Double
    /// Points for one unit.
    var spacing: Double
    /// It only ever stops on multiples of this.
    var snap: Double
    /// What one swipe up or down with VoiceOver changes it by.
    var spokenStep: Double
    var label: String
    var spokenValue: String
    /// Daylight at a value, 0 to 1, drawn behind the lines.
    var light: ((Double) -> Double)?
    var marks: (ClosedRange<Double>) -> [RulerMark]

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @State private var place: Double?
    @State private var from: Double?

    static var height: CGFloat { 58 }

    var body: some View {
        RulerFace(place: place ?? value, spacing: spacing, light: light, marks: marks, palette: palette)
            .frame(height: Self.height)
            .contentShape(.rect)
            .onSidewaysDrag { drag in
                let start = from ?? place ?? value
                from = start
                place = start - drag.distance / spacing
                choose(place ?? value)
            } ended: { drag in
                guard let start = from else { return }
                from = nil
                // Coasts a little further than the finger, but never so far that the place is lost.
                let reach = min(max(drag.predictedDistance, drag.distance - 260), drag.distance + 260), rest = round(start - reach / spacing)
                choose(rest)
                withAnimation(environment.motion(Motion.settle)) { place = rest }
            }
            .onChange(of: value) { _, next in
                guard from == nil, next != place else { return }
                // Near enough, it runs there. From far away it would only be a blur.
                let isNear = abs(next - (place ?? next)) * spacing < 900
                withAnimation(isNear ? environment.motion(Motion.settle) : nil) { place = next }
            }
            .onAppear { place = value }
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(spokenValue)
            .accessibilityAdjustableAction { direction in value += direction == .increment ? spokenStep : -spokenStep }
    }

    private func round(_ value: Double) -> Double { (value / snap).rounded() * snap }

    private func choose(_ next: Double) {
        let next = round(next)
        guard next != value else { return }
        haptics?.tick()
        value = next
    }
}

/// Drawn again for every step of a drag or a settle, and never at rest.
private struct RulerFace: View, @preconcurrency Animatable {
    var place: Double
    var spacing: Double
    var light: ((Double) -> Double)?
    var marks: (ClosedRange<Double>) -> [RulerMark]
    var palette: Palette
    @ScaledMetric(relativeTo: .caption2) private var textSize: CGFloat = 13

    var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let reach = size.width / 2 / spacing, seen = (place - reach - 60 / spacing)...(place + reach + 60 / spacing), foot = size.height - 24
            func x(_ value: Double) -> CGFloat { size.width / 2 + (value - place) * spacing }
            if let light {
                let step = 8 / spacing
                for value in stride(from: (seen.lowerBound / step).rounded(.down) * step, through: seen.upperBound, by: step) {
                    let tone = palette.nightBand.mixed(with: palette.dayBand, by: light(value + step / 2))
                    context.fill(Path(CGRect(x: x(value), y: 0, width: 8.5, height: foot)), with: .color(tone.color))
                }
            }
            for mark in marks(seen) {
                let length: CGFloat = mark.size == 2 ? 17 : (mark.size == 1 ? 11 : 6.5), x = x(mark.at)
                context.fill(Path(CGRect(x: x - 0.5, y: foot - length, width: 1, height: length)), with: .color(palette.text.opacity(mark.size == 0 ? 0.45 : 0.8).color))
                if let label = mark.label {
                    let text = Text(label).font(Font(Typeface.regular.font(size: min(textSize, 17)))).foregroundStyle(palette.textQuiet.color)
                    context.draw(text, at: CGPoint(x: x, y: foot + 5), anchor: .top)
                }
            }
            context.fill(Path(CGRect(x: size.width / 2 - 1, y: 0, width: 2, height: foot)), with: .color(palette.text.color))
            context.fill(Path(CGRect(x: 0, y: foot, width: size.width, height: 0.5)), with: .color(palette.outline.color))
        }
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 0.86), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
    }
}

/// A day and a time on the clock of one place. One ruler serves both: tap the one to set.
struct MomentField: View {
    var title: String
    var moment: Moment
    var place: Place?
    var wording: Wording
    var onChange: (Date) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @State private var setsDay = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 18) { name; Spacer(minLength: 0); buttons }
                VStack(alignment: .leading, spacing: 0) { name; buttons }
            }
            if setsDay {
                DayRulerField(title: "\(title), day", day: moment.day) { onChange(moment.on($0).date) }.transition(.blurFade)
            } else {
                time.transition(.blurFade)
            }
        }
        .animation(environment.motion(Motion.settle), value: setsDay)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textStyle(.body).foregroundStyle(palette.text.color)
            if let place { Text("\(place.city) time").textStyle(.caption).foregroundStyle(palette.textQuiet.color) }
        }
        .fixedSize()
    }

    private var buttons: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            choice(isUp: setsDay, label: "Day, \(Wording.longDate(moment.day))") { Text(Wording.shortDate(moment.day)).textStyle(.heading) } action: { setsDay = true }
            choice(isUp: !setsDay, label: "Time, \(wording.time(moment).spoken)") { ClockLabel(time: wording.time(moment), style: .heading) } action: { setsDay = false }
        }
        .fixedSize()
    }

    private func choice(isUp: Bool, label: String, @ViewBuilder text: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            text().foregroundStyle((isUp ? palette.text : palette.textQuiet).color)
                .padding(.bottom, 3)
                .overlay(alignment: .bottom) { Rectangle().fill(palette.text.color).frame(height: 1.5).opacity(isUp ? 1 : 0) }
                .frame(minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isUp ? [.isSelected] : [])
    }

    private var time: some View {
        let point = place?.point, start = moment.day
        return Ruler(value: Binding { Double(moment.day.number * 1_440 + moment.minuteOfDay) } set: { onChange(date($0)) },
                     spacing: 1.1, snap: 5, spokenStep: 15, label: "\(title), time", spokenValue: "\(wording.time(moment).spoken), \(Wording.longDate(start))",
                     light: point.map { point in { Sunlight(at: date($0)).daylight(at: point) } }) { range in
            stride(from: (range.lowerBound / 5).rounded(.up) * 5, through: range.upperBound, by: 5).map { minute in
                let whole = Int(minute), isHour = whole % 60 == 0
                return RulerMark(at: minute, size: isHour ? 2 : (whole % 15 == 0 ? 1 : 0), label: isHour ? wording.hour((whole / 60) % 24) : nil)
            }
        }
    }

    /// Minutes since 1970 by the wall clock here, as an instant.
    private func date(_ minutes: Double) -> Date {
        let whole = Int(minutes), day = Int((minutes / 1_440).rounded(.down)), rest = whole - day * 1_440
        return Day(number: day).at(rest / 60, rest % 60, in: moment.zone)
    }
}

/// Days on a ruler, for picking one.
struct DayRulerField: View {
    var title: String
    var day: Day
    var onChange: (Day) -> Void

    var body: some View {
        Ruler(value: Binding { Double(day.number) } set: { onChange(Day(number: Int($0))) }, spacing: 20, snap: 1, spokenStep: 1,
              label: title, spokenValue: Wording.longDate(day)) { range in
            (Int(range.lowerBound.rounded(.up))...Int(range.upperBound.rounded(.down))).map { number in
                let day = Day(number: number), date = day.civil.day
                // 1 January 1970 was a Thursday, so Mondays are the fifth of every seven.
                let isMonday = ((number % 7) + 7) % 7 == 4
                return RulerMark(at: Double(number), size: date == 1 ? 2 : (isMonday ? 1 : 0),
                                 label: date == 1 ? Wording.shortMonth(day) : (isMonday && (4...28).contains(date) ? "\(date)" : nil))
            }
        }
    }
}
