import SwiftUI

/// A month to pick a day from. Days after `latest` are shown but cannot be chosen.
struct CalendarGrid: View {
    @Binding var selection: Day
    let latest: Day
    @State private var month: MonthKey

    init(selection: Binding<Day>, latest: Day) {
        _selection = selection
        self.latest = latest
        _month = State(initialValue: selection.wrappedValue.monthKey)
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(month.first.formatted(.dateTime.month(.wide).year()))
                    .typeStyle(.label)
                Spacer()
                IconButton(.left, label: "Previous month") { month = month.adding(months: -1) }
                IconButton(.right, label: "Next month") { month = month.adding(months: 1) }
                    .disabled(month >= latest.monthKey)
                    .opacity(month >= latest.monthKey ? 0.3 : 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 0), count: 7), spacing: 0) {
                ForEach(weekdays, id: \.offset) { weekday in
                    Text(weekday.element)
                        .typeStyle(.caption, maximumScale: 1.4)
                        .foregroundStyle(Palette.inkSoft)
                        .accessibilityHidden(true)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(month.days) { day in cell(day) }
            }
        }
        .sensoryFeedback(Haptic.tick, trigger: selection)
    }

    private func cell(_ day: Day) -> some View {
        let isSelected = day == selection
        return Button { selection = day } label: {
            Text(verbatim: String(day.day))
                .typeStyle(.amount, maximumScale: 1.4)
                .foregroundStyle(isSelected ? Palette.onInk : Palette.ink)
                .frame(maxWidth: .infinity, minHeight: Space.target)
                .background { if isSelected { Circle().fill(Palette.ink).frame(width: 40, height: 40) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(day > latest)
        .opacity(day > latest ? 0.35 : 1)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var firstWeekday: Int { Calendar.autoupdatingCurrent.firstWeekday }
    private var leadingBlanks: Int { (month.first.weekday - firstWeekday + 7) % 7 }

    private var weekdays: [(offset: Int, element: String)] {
        let symbols = Calendar.autoupdatingCurrent.veryShortStandaloneWeekdaySymbols
        let rotated = (0..<7).map { symbols[($0 + firstWeekday - 1) % 7] }
        return Array(rotated.enumerated())
    }
}

#Preview("Calendar") {
    @Previewable @State var day = Day(2026, 2, 14)
    CalendarGrid(selection: $day, latest: Day(2026, 2, 20))
        .padding()
        .foregroundStyle(Palette.ink)
        .background(Palette.sheet)
}
