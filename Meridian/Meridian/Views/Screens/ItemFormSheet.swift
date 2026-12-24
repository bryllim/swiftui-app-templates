import SwiftUI

/// Adds or changes anything on the trip.
struct ItemFormSheet: View {
    @State private var model: ItemFormModel
    let root: RootViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    init(model: ItemFormModel, root: RootViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.root, self.onClose) = (root, onClose)
    }

    var body: some View {
        FormSheet(model: model, title: model.isNew ? "Add to the plan" : "Edit", saveTitle: model.isNew ? "Add" : "Save", choosing: choosing, height: 760, onClose: onClose) {
            if model.choosing != nil {
                PlaceSearch(nearby: nearby) { model.choose($0) }
            } else {
                fields
            }
        }
    }

    private var choosing: (title: String, back: () -> Void)? {
        model.choosing.map { end in
            (end == .to ? "Going to" : (model.draft.kind.isTravel ? "Leaving from" : "Where"), { model.choosing = nil })
        }
    }

    /// Everywhere this trip already goes.
    private var nearby: [Place] {
        guard let trip = model.state.value else { return [] }
        var ids: [Place.ID] = []
        for id in [trip.home, trip.destination] + trip.ordered.flatMap({ [$0.from, $0.to].compactMap { $0 } }) where !ids.contains(id) { ids.append(id) }
        return ids.compactMap(Atlas.place)
    }

    private var fields: some View {
        let draft = model.draft
        return VStack(alignment: .leading, spacing: 0) {
            ScaleChoice(label: "Kind", choices: TripItem.Kind.allCases, chosen: draft.kind, title: { $0 == .reservation ? "Table" : Wording.kind($0) }, icon: Icon.init) { model.setKind($0) }
                .padding(.bottom, Metrics.small)
            if draft.kind.isTravel {
                ChoiceRow(title: "From", value: name(draft.from)) { model.choosing = .from }
                ChoiceRow(title: "To", value: name(draft.to)) { model.choosing = .to }
                FieldRow(title: "Title", text: $model.title, prompt: model.suggestedTitle.isEmpty ? "Optional" : model.suggestedTitle)
            } else {
                FieldRow(title: "Title", text: $model.title, prompt: model.suggestedTitle.isEmpty ? "What it is" : model.suggestedTitle)
                ChoiceRow(title: "Where", value: name(draft.from)) { model.choosing = .from }
            }
            MomentField(title: draft.kind == .stay ? "Check in" : (draft.kind.isTravel ? "Leaves" : "Starts"), moment: draft.start, place: Atlas.place(draft.from), wording: model.wording) { model.setStart($0) }
                .padding(.top, 18)
            MomentField(title: draft.kind == .stay ? "Check out" : (draft.kind.isTravel ? "Arrives" : "Ends"), moment: draft.end,
                        place: Atlas.place(draft.kind.isTravel ? draft.to ?? draft.from : draft.from), wording: model.wording) { model.setEnd($0) }
                .padding(.top, 14)
            summary
            rest(draft)
        }
        .animation(environment.motion(Motion.settle), value: draft.kind)
    }

    /// How long it is, and anything about it that will not work.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.draft.duration >= 0 {
                Text(model.draft.kind == .stay ? Wording.plural(max(model.draft.end.day - model.draft.start.day, 0), "night") : Wording.duration(model.draft.duration))
                    .textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            if let warning = model.warning {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    IconView(.caution, size: 16).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                    Text(warning).textStyle(.captionStrong)
                }
                .foregroundStyle(palette.text.color)
                .transition(.blurFade)
            }
        }
        .padding(.top, Metrics.small)
        .padding(.bottom, Metrics.small)
        .animation(environment.motion(Motion.settle), value: model.warning)
    }

    @ViewBuilder
    private func rest(_ draft: TripItem) -> some View {
        if draft.kind != .stay {
            StepRow(title: "Set off before", value: draft.headStart == 0 ? "No need" : Wording.duration(minutes: draft.headStart)) { model.setHeadStart(draft.headStart + $0 * 5) }
        }
        FieldRow(title: "Reference", text: Binding { draft.reference } set: { model.setReference($0) }, prompt: "Optional", entry: .code)
        FieldRow(title: "Notes", text: Binding { draft.note } set: { model.setNote($0) }, prompt: "Optional", isLong: true)
        CheckRow(title: "Needs booking", isDone: draft.needsBooking) { model.setNeedsBooking(!draft.needsBooking) }
        if draft.needsBooking { CheckRow(title: "Booked", isDone: draft.isBooked) { model.setBooked(!draft.isBooked) } }
        if let id = model.id {
            FormDelete(title: "Delete", question: "Tap again to delete \(draft.title)") {
                guard await model.delete() else { return false }
                // Its own page has nothing left to show.
                root.close(.item(id))
                return true
            }
        }
    }

    private func name(_ id: Place.ID?) -> String? {
        Atlas.place(id).map { $0.isAirport ? "\($0.name), \($0.id)" : $0.name }
    }
}

#if DEBUG
#Preview("Edit, dark") { PreviewStage(.plan, sheets: [.itemForm(SampleTrips.flightID, on: nil)]) }
#Preview("Edit, light") { PreviewStage(.plan, sheets: [.itemForm(SampleTrips.flightID, on: nil)], scheme: .light) }
#Preview("Edit, loading, dark") { PreviewStage(.plan, .loading, sheets: [.itemForm(SampleTrips.flightID, on: nil)]) }
#Preview("Edit, loading, light") { PreviewStage(.plan, .loading, sheets: [.itemForm(SampleTrips.flightID, on: nil)], scheme: .light) }
#Preview("Edit, error, dark") { PreviewStage(.plan, .error, sheets: [.itemForm(SampleTrips.flightID, on: nil)]) }
#Preview("Edit, error, light") { PreviewStage(.plan, .error, sheets: [.itemForm(SampleTrips.flightID, on: nil)], scheme: .light) }
#Preview("Add, dark") { PreviewStage(.plan, sheets: [.itemForm(nil, on: nil)]) }
#Preview("Add, light") { PreviewStage(.plan, sheets: [.itemForm(nil, on: nil)], scheme: .light) }
#endif
