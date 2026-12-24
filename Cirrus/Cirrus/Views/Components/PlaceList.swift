import SwiftUI

/// Strips of sky stacked without a gap. A tap opens one, a swipe to the left takes one away, and while they are being
/// arranged each can be dragged by its grip.
struct PlaceList: View {
    var model: PlacesViewModel
    var open: (PlaceRow) -> Void

    @State private var dragged: Place.ID?
    /// Falls back by itself, even when a call or an alert takes the touch away and the drag never ends.
    @GestureState private var isHeld = false
    @State private var swipes = SwipeGuard()
    /// Where the dragged strip's top edge was when it was picked up.
    @State private var startTop: CGFloat = 0
    @State private var translation: CGFloat = 0
    /// The strip that has been swiped aside, and by how much.
    @State private var swiped: Place.ID?
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize

    private var height: CGFloat { PlaceStrip.height(typeSize) }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                let isDragged = row.id == dragged
                SwipeToRemove(isOpen: swiped == row.id, isEnabled: !model.isArranging, swipes: swipes, setOpen: { swiped = $0 ? row.id : nil }, remove: { await remove(row) }) {
                    strip(row)
                }
                .overlay(alignment: .trailing) { if model.isArranging { handles(row).transition(.opacity) } }
                // The strip has already moved to its new place; this keeps it under the finger.
                .offset(y: isDragged ? startTop + translation - CGFloat(index) * height : 0)
                .zIndex(isDragged ? 1 : 0)
                .shadow(color: .black.opacity(isDragged ? 0.5 : 0), radius: 24, y: 10)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(row.isOpen ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel(spoken(row))
                .accessibilityValue("Place \(index + 1) of \(model.rows.count)")
                .accessibilityAction { act(row) }
                .accessibilityAction(named: "Move up") { Task { await model.nudge(row.id, by: -1) } }
                .accessibilityAction(named: "Move down") { Task { await model.nudge(row.id, by: 1) } }
                .accessibilityAction(named: "Remove") { Task { await model.delete(row.id) } }
                .transition(.opacity)
            }
        }
        .onChange(of: isHeld) { _, held in
            if !held, let dragged { letGo(PlaceDrag(model: model, id: dragged, height: height), moved: translation) }
        }
    }

    private func strip(_ row: PlaceRow) -> some View {
        Button { tap(row) } label: {
            PlaceStrip(row: row, now: model.now, degrees: model.degrees(row), clock: model.clock(row), sentence: model.sentence(row), isArranging: model.isArranging).contentShape(.rect)
        }
        .buttonStyle(StripStyle())
    }

    private func tap(_ row: PlaceRow) { if swipes.allowsTap() { act(row) } }

    private func act(_ row: PlaceRow) {
        guard !model.isArranging else { return }
        if swiped != nil {
            swiped = nil
        } else if row.weather == .failed {
            Task { await model.retry(row.id) }
        } else {
            open(row)
        }
    }

    private func spoken(_ row: PlaceRow) -> String {
        switch row.weather {
        case .waiting: "\(row.place.name), fetching the weather"
        case .failed: "\(row.place.name), \(model.clock(row)). The weather did not arrive. Double tap to try again"
        case .ready: "\(row.place.name), \(model.clock(row)), \(model.degrees(row) ?? 0) degrees. \(model.sentence(row))"
        }
    }

    private func remove(_ row: PlaceRow) async -> Bool {
        guard await model.delete(row.id) else { return false }
        swiped = nil
        return true
    }

    // MARK: Arranging

    private func handles(_ row: PlaceRow) -> some View {
        HStack(spacing: 8) {
            IconButton(icon: .close, label: "Remove \(row.place.name)") { Task { await model.delete(row.id) } }
            IconView(.grip).frame(width: Metrics.target, height: height).contentShape(.rect).highPriorityGesture(drag(row))
        }
        .padding(.leading, 40)
        .padding(.trailing, Metrics.margin - 10)
        .frame(height: height)
        .foregroundStyle(Ink.light)
        .background { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing).allowsHitTesting(false) }
    }

    private func drag(_ row: PlaceRow) -> some Gesture {
        let drag = PlaceDrag(model: model, id: row.id, height: height)
        // Global, because the strip itself moves under the finger. It starts at once, which is safe for scrolling
        // because only the grip listens.
        return DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isHeld) { _, isHeld, _ in isHeld = true }
            .onChanged { value in
                if dragged == nil {
                    startTop = drag.top
                    haptics?.tick()
                    withAnimation(environment.motion(Motion.tap)) { dragged = row.id }
                }
                translation = value.translation.height
                guard drag.destination(from: startTop, moved: value.translation.height) != nil else { return }
                haptics?.tick()
                withAnimation(environment.motion(Motion.settle)) { drag.follow(from: startTop, moved: value.translation.height) }
            }
            .onEnded { letGo(drag, moved: $0.translation.height) }
    }

    private func letGo(_ drag: PlaceDrag, moved: CGFloat) {
        let start = startTop
        withAnimation(environment.motion(Motion.settle)) {
            drag.follow(from: start, moved: moved)
            (dragged, translation) = (nil, 0)
        }
        Task { await drag.end(from: start, moved: moved) }
    }
}

/// A strip dims under the finger but does not shrink, which would show gaps between skies.
private struct StripStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay { Color.black.opacity(configuration.isPressed ? 0.22 : 0).allowsHitTesting(false) }.animation(Motion.tap, value: configuration.isPressed)
    }
}
