import SwiftUI

/// One thing to pack.
struct ThingSheet: View {
    @State private var model: ThingFormModel
    let pack: PackViewModel
    var onClose: () -> Void

    @Environment(\.palette) private var palette

    init(model: ThingFormModel, pack: PackViewModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        (self.pack, self.onClose) = (pack, onClose)
    }

    var body: some View {
        FormSheet(model: model, title: model.isNew ? "Add to a bag" : "Edit", saveTitle: model.isNew ? "Add" : "Save", height: 330, onClose: onClose) {
            VStack(alignment: .leading, spacing: 0) {
                FieldRow(title: "What", text: $model.name, prompt: "Raincoat")
                StepRow(title: "How many", value: "\(model.count)") { model.setCount(model.count + $0) }
                if model.bags.count > 1 {
                    Text("Bag").textStyle(.body).foregroundStyle(palette.textQuiet.color).padding(.top, 14)
                    ForEach(model.bags) { bag in CheckRow(title: bag.name, isDone: bag.id == model.bag) { model.bag = bag.id } }
                }
                if let thing = model.bags.flatMap(\.things).first(where: { $0.id == model.id }) { RemoveThing(thing: thing, pack: pack) }
            }
        }
    }

    /// Goes at once, because it can be undone from the list.
    private struct RemoveThing: View {
        var thing: Bag.Thing
        let pack: PackViewModel
        @Environment(\.dismissSheet) private var dismiss

        var body: some View {
            QuietButton(title: "Remove from the list") {
                Task { await pack.remove(thing) }
                dismiss()
            }
            .padding(.top, Metrics.small)
        }
    }
}

/// A bag's name.
struct BagSheet: View {
    @State private var model: BagFormModel
    var onClose: () -> Void

    init(model: BagFormModel, onClose: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.onClose = onClose
    }

    var body: some View {
        FormSheet(model: model, title: model.isNew ? "New bag" : "Edit bag", saveTitle: model.isNew ? "Add" : "Save", height: 110, onClose: onClose) {
            VStack(alignment: .leading, spacing: 0) {
                FieldRow(title: "Name", text: $model.name, prompt: "Suitcase")
                if !model.isNew {
                    FormDelete(title: "Remove this bag", question: model.count == 0 ? "Tap again to remove it" : "Tap again to remove it and the \(Wording.plural(model.count, "thing")) in it", delete: model.delete)
                }
            }
        }
    }
}

#if DEBUG
#Preview("Thing, dark") { PreviewStage(.pack, sheets: [.thing(SampleTrips.thingID, bag: nil)]) }
#Preview("Thing, light") { PreviewStage(.pack, sheets: [.thing(SampleTrips.thingID, bag: nil)], scheme: .light) }
#Preview("Thing, loading, dark") { PreviewStage(.pack, .loading, sheets: [.thing(SampleTrips.thingID, bag: nil)]) }
#Preview("Thing, loading, light") { PreviewStage(.pack, .loading, sheets: [.thing(SampleTrips.thingID, bag: nil)], scheme: .light) }
#Preview("Thing, error, dark") { PreviewStage(.pack, .error, sheets: [.thing(SampleTrips.thingID, bag: nil)]) }
#Preview("Thing, error, light") { PreviewStage(.pack, .error, sheets: [.thing(SampleTrips.thingID, bag: nil)], scheme: .light) }
#Preview("New thing, dark") { PreviewStage(.pack, sheets: [.thing(nil, bag: nil)]) }
#Preview("New thing, light") { PreviewStage(.pack, sheets: [.thing(nil, bag: nil)], scheme: .light) }
#Preview("Bag, dark") { PreviewStage(.pack, sheets: [.bag(SampleTrips.bagID)]) }
#Preview("Bag, light") { PreviewStage(.pack, sheets: [.bag(SampleTrips.bagID)], scheme: .light) }
#endif
