import SwiftUI

/// The lifts in a session, in order. Tap one to open its numbers, drag the grip to reorder.
struct RoutineItemList: View {
    let viewModel: RoutineEditorViewModel
    @State private var openID: RoutineItem.ID?
    /// The row being carried: where it started, how far the finger has gone, and where it would land.
    @State private var carried: Carried?
    @GestureState private var isGripped = false
    @State private var rowHeight: CGFloat = 64
    @State private var moves = 0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(viewModel.items.enumerated()), id: \.element.id) { index, item in
                let isCarried = carried?.id == item.id
                row(item)
                    .background { carriedSurface(isCarried) }
                    .scaleEffect(isCarried && !motion.isReduced ? 1.02 : 1)
                    .animation(motion.press, value: isCarried)
                    .offset(y: isCarried ? carried?.travel ?? 0 : 0)
                    .offset(y: makeWay(index))
                    .animation(isCarried ? nil : motion.settle, value: carried?.target)
                    .zIndex(isCarried ? 1 : 0)
            }
            Hairline()
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: moves)
        .coordinateSpace(name: "routine list")
        // Fires on a clean lift and on a cancelled gesture alike, so a row can never be left hanging.
        .onChange(of: isGripped) { _, gripped in if !gripped { drop() } }
    }

    private func row(_ item: RoutineItem) -> some View {
        let isOpen = openID == item.id
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { withAnimation(motion.move) { openID = isOpen ? nil : item.id } } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.exercise.name).type(.row)
                        Text(summary(item)).type(.label).foregroundStyle(palette.inkSoft.color)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(QuietStyle())
                .accessibilityHint(isOpen ? "Closes its numbers" : "Opens its numbers")
                .accessibilityAction(named: "Move up") { move(item, by: -1) }
                .accessibilityAction(named: "Move down") { move(item, by: 1) }
                .accessibilityAction(named: "Remove") { remove(item) }
                IconView(.grip, size: 24).foregroundStyle(palette.inkSoft.color)
                    .frame(width: 52, height: 56, alignment: .trailing).contentShape(Rectangle())
                    .highPriorityGesture(reorder(item))
                    .accessibilityHidden(true)
            }
            .background {
                GeometryReader { proxy in
                    Color.clear.onAppear { rowHeight = proxy.size.height }
                        .onChange(of: proxy.size.height) { _, height in rowHeight = height }
                }
            }
            if isOpen { numbers(item).padding(.bottom, 16).transition(motion.replacement) }
        }
        .overlay(alignment: .top) { Hairline().opacity(carried?.id == item.id ? 0 : 1) }
    }

    private func summary(_ item: RoutineItem) -> String {
        let weight = item.startingWeight.isZero ? "" : ", from \(WeightFormat.text(item.startingWeight, in: viewModel.preferences.unit))"
        let rest = item.rest > 0 ? ", rest \(DurationFormat.clock(Int(item.rest)))" : ", no rest"
        return "\(item.sets) × \(item.reps)\(weight)\(rest)"
    }

    private func numbers(_ item: RoutineItem) -> some View {
        VStack(spacing: 2) {
            StepperRow(title: "Sets", value: "\(item.sets)") { viewModel.changeSets(item.id, by: $0) }
            StepperRow(title: "Reps", value: "\(item.reps)") { viewModel.changeReps(item.id, by: $0) }
            StepperRow(title: "First weight", value: WeightFormat.text(item.startingWeight, in: viewModel.preferences.unit)) {
                viewModel.changeWeight(item.id, by: $0)
            }
            StepperRow(title: "Rest", value: DurationFormat.clock(Int(item.rest)), spokenValue: DurationFormat.spoken(Int(item.rest))) {
                viewModel.changeRest(item.id, by: $0)
            }
            TextButton(title: "Remove from the session", icon: .trash, isQuiet: true) { remove(item) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func remove(_ item: RoutineItem) {
        withAnimation(motion.move) { viewModel.remove(item.id) }
    }

    /// For VoiceOver, which reorders with actions instead of a drag.
    private func move(_ item: RoutineItem, by offset: Int) {
        withAnimation(motion.settle) { viewModel.move(item.id, by: offset) }
        moves += 1
    }

    // MARK: Reordering

    private struct Carried {
        let id: RoutineItem.ID
        let home: Int
        var travel: CGFloat = 0
        var target: Int
    }

    /// A row in the hand comes one step closer: lighter, with a lit edge and a shadow on the ones below.
    private func carriedSurface(_ isCarried: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return shape.fill(palette.ink.over(palette.raised, opacity: palette.isBright ? 0 : 0.07).color)
            .overlay { shape.strokeBorder(.white.opacity(palette.edge), lineWidth: 1) }
            .shadow(color: .black.opacity(palette.isBright ? 0.18 : 0.6), radius: 18, y: 10)
            .padding(.horizontal, -14)
            .opacity(isCarried ? 1 : 0)
    }

    /// How far a row steps aside for the one being carried past it.
    private func makeWay(_ index: Int) -> CGFloat {
        guard let carried, index != carried.home else { return 0 }
        if carried.home < index, index <= carried.target { return -rowHeight }
        if carried.target <= index, index < carried.home { return rowHeight }
        return 0
    }

    /// The order only changes on release. Until then rows are just offset, so nothing is laid out mid-drag.
    private func reorder(_ item: RoutineItem) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("routine list"))
            .updating($isGripped) { _, gripped, _ in gripped = true }
            .onChanged { value in
                let items = viewModel.items
                if carried?.id != item.id {
                    guard let home = items.firstIndex(where: { $0.id == item.id }) else { return }
                    openID = nil
                    carried = Carried(id: item.id, home: home, target: home)
                }
                guard var next = carried else { return }
                next.travel = value.translation.height
                next.target = min(max(next.home + Int((next.travel / rowHeight).rounded()), 0), items.count - 1)
                if next.target != carried?.target { moves += 1 }
                carried = next
            }
    }

    private func drop() {
        guard let landing = carried else { return }
        withAnimation(motion.settle) {
            carried?.travel = CGFloat(landing.target - landing.home) * rowHeight
        } completion: {
            // Every row already looks right, so the real move must not animate.
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                viewModel.move(landing.id, by: landing.target - landing.home)
                carried = nil
            }
        }
    }
}

#Preview("Routine items") {
    let data = SeedData.make(now: Date(), calendar: .current)
    let device = QuietDevice()
    let context = AppContext(repository: MockWorkoutRepository(data: data), screen: device, alerts: device)
    let model = RoutineEditorViewModel(routineID: data.routines.first?.id, context: context)
    return ScrollView { RoutineItemList(viewModel: model).padding(20) }.task { await model.load() }
}
