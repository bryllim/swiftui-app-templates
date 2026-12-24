import Foundation

/// The arithmetic of dragging a strip by its grip. It asks the model where things are at every step and keeps nothing from
/// before the drag, because the closures of a gesture may have been made long before the finger moved.
@MainActor
struct PlaceDrag {
    let model: PlacesViewModel
    let id: Place.ID
    /// Of one strip.
    let height: Double

    var index: Int? { model.rows.firstIndex { $0.id == id } }
    /// Where the strip's top edge lies in the list.
    var top: Double { Double(index ?? 0) * height }

    /// Where the strip belongs once it has been dragged this far from where it was picked up, or nil if it is there already.
    func destination(from start: Double, moved: Double) -> Int? {
        guard let index else { return nil }
        let target = min(max(Int(((start + moved) / height).rounded()), 0), model.rows.count - 1)
        return target == index ? nil : target
    }

    func follow(from start: Double, moved: Double) {
        if let target = destination(from: start, moved: moved) { model.move(id, to: target) }
    }

    /// Lets go: puts the strip where the finger really ended, whatever the last step before was, and saves.
    func end(from start: Double, moved: Double) async {
        follow(from: start, moved: moved)
        await model.keepOrder()
    }
}
