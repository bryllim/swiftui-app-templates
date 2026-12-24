import SwiftUI

/// The journal pulled back until each day is one small drop. Days without writing are empty.
struct MonthLights: View {
    let months: [JournalMonth]
    let today: LocalDay
    let top: CGFloat
    /// The journal is still being read, so which days are written isn't known yet.
    var isWaiting = false
    let open: (LocalDay) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Space.wide + Space.small) {
                ForEach(months) { MonthOfLights(month: $0, today: today, isWaiting: isWaiting, open: open) }
            }
            .padding(.top, top)
            .padding(.bottom, WritingBar.height + 90)
        }
        .scrollIndicators(.hidden)
    }
}

struct MonthOfLights: View {
    let month: JournalMonth
    let today: LocalDay
    var isWaiting = false
    let open: (LocalDay) -> Void
    @Shades private var shades
    @Environment(\.calendar) private var calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(month.month.year == today.year ? DayText.month(month.month) : DayText.monthAndYear(month.month))
                .typeset(.display)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(shades.strong)
                .waiting(isWaiting, .display)
                .accessibilityAddTraits(.isHeader)
            Text(isWaiting ? "20 pages, mostly bright" : month.summary)
                .typeset(.body)
                .foregroundStyle(shades.soft)
                .waiting(isWaiting, .body)
                .padding(.bottom, Space.roomy)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(0..<month.month.leadingBlanks(firstWeekday: calendar.firstWeekday), id: \.self) { _ in
                    Color.clear.frame(height: 52)
                }
                ForEach(month.days) { day in
                    if let mood = day.mood {
                        Button { open(day.day) } label: { DayDrop(mood: mood, letters: day.entries.reduce(0) { $0 + $1.text.count }) }
                            .buttonStyle(FadeButtonStyle())
                            .accessibilityLabel(DayText.full(day.day))
                            .accessibilityValue(mood.name)
                    } else {
                        unlit(isToday: day.day == today && !isWaiting, isAhead: day.day > today)
                    }
                }
            }
            .padding(.horizontal, -Space.snug)
        }
        .padding(.horizontal, Space.margin)
    }

    private func unlit(isToday: Bool, isAhead: Bool) -> some View {
        Circle()
            .strokeBorder(isToday ? shades.soft : .clear, lineWidth: 1)
            .background(Circle().fill(isToday ? .clear : shades.hairline))
            .frame(width: isToday ? 12 : 4, height: isToday ? 12 : 4)
            .opacity(isAhead ? 0.55 : 1)
            .frame(maxWidth: .infinity, minHeight: 52)
            .accessibilityHidden(true)
    }
}

/// One written day: the glass of its mood, the same shape as everywhere else, lying in a little of its own light.
/// The more was written, the larger it is.
struct DayDrop: View {
    let mood: Mood
    let letters: Int
    @Environment(\.colorScheme) private var scheme

    /// The glass takes up three fifths of this.
    private var size: CGFloat { 38 + 18 * smoothstep(20, 300, Double(letters)) }

    var body: some View {
        let light = scheme == .dark ? MoodLight.dark(mood) : MoodLight.light(mood)
        GlassDrop(poise: GlassDrop.mood(mood), size: size, place: MapPoint(x: 0.5, y: 0.6), isLive: false)
            .background {
                RadialGradient(
                    stops: (0...8).map { step in
                        let distance = Double(step) / 8
                        return .init(color: light.near.color.opacity(0.42 * exp(-distance * distance * 3) * (1 - distance)), location: distance)
                    },
                    center: .center, startRadius: 0, endRadius: size * 0.62
                )
                .frame(width: size * 1.24, height: size * 1.24)
            }
            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
            .contentShape(Rectangle())
    }
}
