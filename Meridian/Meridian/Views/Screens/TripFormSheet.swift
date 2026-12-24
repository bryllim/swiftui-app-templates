import SwiftUI

/// A new trip, or the name, places and dates of one there is.
struct TripFormSheet: View {
    @State private var model: TripFormModel
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: TripFormModel, root: RootViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.root, self.onClose) = (root, onClose)
    }

    var body: some View {
        FormSheet(model: model, title: model.isNew ? "New trip" : "Edit trip", saveTitle: model.isNew ? "Plan this trip" : "Save", choosing: choosing, height: 440, onClose: close) {
            if model.choosing != nil {
                PlaceSearch(nearby: Self.first) { model.choose($0) }
            } else {
                fields
            }
        }
    }

    private var choosing: (title: String, back: () -> Void)? {
        model.choosing.map { ($0 == .home ? "Starting from" : "Going to", { model.choosing = nil }) }
    }

    /// A new trip is opened as soon as it is made, so the list it was made from goes too.
    private func close() {
        onClose()
        if model.isNew, model.desk.chosen != nil { root.close(.trips) }
    }

    /// A few to start with, so the list is never blank.
    private static let first = ["london", "paris", "newyork", "tokyo", "singapore", "sydney", "capetown", "lisbon"].compactMap(Atlas.place)

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceRow(title: "To", value: Atlas.place(model.destination).map { "\($0.city), \($0.country)" }) { model.choosing = .destination }
            ChoiceRow(title: "From", value: Atlas.place(model.home).map { "\($0.city), \($0.country)" }) { model.choosing = .home }
            FieldRow(title: "Name", text: $model.name, prompt: model.suggestedName.isEmpty ? "Optional" : model.suggestedName, entry: .name)
            date("First day", model.leaves) { model.setLeaves($0) }
            if model.canMovePlan {
                CheckRow(title: "Move everything planned by \(Wording.plural(abs(model.shift), "day")) too", isDone: model.movesPlan) { model.movesPlan.toggle() }
            }
            date("Last day", model.returns) { model.setReturns($0) }
            Text(Wording.plural(model.returns - model.leaves + 1, "day")).textStyle(.caption).foregroundStyle(palette.textQuiet.color).padding(.top, 6)
        }
    }

    private func date(_ title: String, _ day: Day, _ change: @escaping (Day) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).textStyle(.body).foregroundStyle(palette.textQuiet.color).frame(maxWidth: .infinity, alignment: .leading)
                Text(Wording.shortDate(day)).textStyle(.heading).foregroundStyle(palette.text.color)
            }
            .accessibilityHidden(true)
            DayRulerField(title: title, day: day, onChange: change)
        }
        .padding(.top, 18)
    }
}

#if DEBUG
#Preview("Edit trip, dark") { PreviewStage(.now, sheets: [.tripForm(SampleTrips.japanID)]) }
#Preview("Edit trip, light") { PreviewStage(.now, sheets: [.tripForm(SampleTrips.japanID)], scheme: .light) }
#Preview("Edit trip, loading, dark") { PreviewStage(.now, .loading, sheets: [.tripForm(SampleTrips.japanID)]) }
#Preview("Edit trip, loading, light") { PreviewStage(.now, .loading, sheets: [.tripForm(SampleTrips.japanID)], scheme: .light) }
#Preview("Edit trip, error, dark") { PreviewStage(.now, .error, sheets: [.tripForm(SampleTrips.japanID)]) }
#Preview("Edit trip, error, light") { PreviewStage(.now, .error, sheets: [.tripForm(SampleTrips.japanID)], scheme: .light) }
#Preview("New trip, dark") { PreviewStage(.now, sheets: [.tripForm(nil)]) }
#Preview("New trip, light") { PreviewStage(.now, sheets: [.tripForm(nil)], scheme: .light) }
#endif
