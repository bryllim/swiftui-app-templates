import SwiftUI

/// A goal and its pearl. Money going in shows first as a layer of light round it; saving closes the
/// light into the pearl. The deposit that reaches the target fills it to its outline.
struct SavingsSheet: View {
    @State var model: SavingsViewModel
    let onClose: () -> Void
    let onEdit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var refusals = 0
    @State private var width: CGFloat = 320
    @State private var arrivals = 0
    /// Holds the light back until a finished pearl has reached its full size.
    @State private var isWhole = false

    var body: some View {
        EditorFrame(
            form: .savings,
            title: model.state.value?.goal.name ?? "Goal",
            state: model.state, saveFailed: model.saveFailed, onEdit: model.stage == .looking ? onEdit : nil,
            onClose: onClose, retry: model.load
        ) { context in
            VStack(alignment: .leading, spacing: 0) {
                pearl(context.goal)
                ZStack(alignment: .topLeading) {
                    switch model.stage {
                    case .looking: reading(context).transition(.blurred)
                    case .moving: moving(context).transition(.blurred)
                    case .finished: finished(context).transition(.blurred)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
            .motion(.surface, value: model.stage)
        } more: { context in
            deposits(context)
        } footer: { context in
            footer(context)
        }
        .task { await model.load() }
        .sensoryFeedback(Haptic.saved, trigger: arrivals)
    }

    // MARK: Pearl

    private func pearl(_ goal: Goal) -> some View {
        let isLit = model.stage == .finished ? isWhole : goal.isReached
        return GrowingPearl(
            progress: goal.progress, next: model.nextProgress, layers: goal.isReached ? [] : goal.layers,
            light: (isLit ? PearlMood.whole : .bright).light
        )
        .modifier(PearlRoom(isMoving: model.stage == .moving))
        .motion(.light, value: goal.progress)
        .motion(.light, value: isLit)
        .motion(.count, value: model.nextProgress)
        .task(id: model.stage) {
            guard model.stage == .finished else { return isWhole = false }
            // The pearl grows to its outline first, and only then does the room light up.
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 650))
            if !Task.isCancelled { isWhole = true }
        }
    }

    // MARK: Looking

    private func reading(_ context: SavingsContext) -> some View {
        let goal = context.goal
        return VStack(spacing: 0) {
            FigureText(money: goal.saved, format: context.money, width: width, size: 60).padding(.top, 38)
            Text(goal.isReached ? "All of it saved." : "\(context.money.string(goal.target - goal.saved)) to go, out of \(context.money.string(goal.target)).")
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func deposits(_ context: SavingsContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Layer by layer")
            let movements = Array(context.goal.movements.reversed())
            if movements.isEmpty { Text("Nothing has gone in yet.").typeStyle(.body).foregroundStyle(Palette.inkSoft) }
            ForEach(movements) { movement in
                HStack(alignment: .firstTextBaseline) {
                    Text(movement.day.formatted(.dateTime.day().month(.wide).year())).typeStyle(.label)
                    Spacer()
                    Text(verbatim: context.money.signed(movement.amount)).typeStyle(.amount)
                }
                .padding(.vertical, Space.row)
                .accessibilityElement(children: .combine)
                if movement.id != movements.last?.id { RowRule(inset: 0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.edge)
        .padding(.bottom, 24)
    }

    // MARK: Moving

    private func moving(_ context: SavingsContext) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.direction == .putIn ? "Put in" : "Take out")
                .typeStyle(.label, maximumScale: 1.5)
                .foregroundStyle(Palette.inkSoft)
                .sheetGap(20)
            EntryAmount(entry: model.entry, format: context.money, refusals: refusals).padding(.top, 14)
            Text(guide(context))
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .topLeading)
                .padding(.top, 16)
        }
    }

    private func guide(_ context: SavingsContext) -> String {
        let money = context.money
        if model.isTakingTooMuch { return "There's only \(money.string(context.goal.saved)) in here." }
        if model.direction == .takeOut {
            return "\(money.string(context.goal.saved)) saved. What you take out goes back into this month."
        }
        if model.fromEveryday > .zero, !model.entry.isZero {
            return "\(money.string(model.fromEveryday)) of this comes out of what is left to spend."
        }
        return context.waiting > .zero
            ? "\(money.string(context.waiting)) is set aside this month and not in a goal yet."
            : "This month's set-aside is used up, so this comes out of what is left to spend."
    }

    // MARK: Finished

    private func finished(_ context: SavingsContext) -> some View {
        VStack(spacing: 0) {
            FigureText(money: context.goal.saved, format: context.money, width: width, size: 60).padding(.top, 38)
            Text("That's all of it. \(context.goal.name) is paid for.")
                .typeStyle(.body)
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { AccessibilityNotification.Announcement("\(context.goal.name) is fully saved").post() }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(_ context: SavingsContext) -> some View {
        switch model.stage {
        case .looking:
            VStack(spacing: 4) {
                if context.goal.isReached {
                    Button("Take money out") { model.begin(.takeOut) }.buttonStyle(ActionStyle(weight: .secondary, fillsWidth: true))
                } else {
                    Button("Put money in") { model.begin(.putIn) }.buttonStyle(ActionStyle(fillsWidth: true))
                    if context.goal.saved > .zero {
                        Button("Take some out") { model.begin(.takeOut) }.buttonStyle(ActionStyle(weight: .plain, fillsWidth: true))
                    }
                }
            }
            .padding(.horizontal, Space.edge)
            .padding(.top, 14)
        case .moving:
            VStack(spacing: 0) {
                EntryFooter(
                    currency: context.money.currency, title: model.direction == .putIn ? "Put in" : "Take out", canSave: model.canSave,
                    press: { model.entry.press($0) },
                    onRefused: { refusals += 1 },
                    save: { if await model.save() { arrivals += 1 } }
                )
                Button("Cancel", action: model.stopMoving).buttonStyle(ActionStyle(weight: .plain, fillsWidth: true))
            }
        case .finished:
            Button("Done", action: onClose)
                .buttonStyle(ActionStyle(fillsWidth: true))
                .padding(.horizontal, Space.edge)
                .padding(.top, 14)
        }
    }
}

/// The pearl steps back while an amount is typed, further on a short phone.
private struct PearlRoom: ViewModifier {
    let isMoving: Bool
    @Environment(\.isShortSheet) private var isShort
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isTight: Bool { isShort || typeSize.isAccessibilitySize }

    func body(content: Content) -> some View {
        content
            .frame(width: isMoving ? (isTight ? 84 : 128) : (isTight ? 200 : 236))
            .frame(maxWidth: .infinity)
            .padding(.top, isMoving ? 0 : 14)
            // At the largest text sizes the amount needs all the room there is.
            .frame(height: isMoving && typeSize.isAccessibilitySize ? 0 : nil)
            .opacity(isMoving && typeSize.isAccessibilitySize ? 0 : 1)
    }
}

#if DEBUG
private struct SavingsPreview: View {
    let state: DemoState
    var goal = SeedLedger.firstGoalID

    var body: some View {
        SavingsSheet(
            model: SavingsViewModel(repository: state.repository(), clock: .fixed(DemoState.day), goalID: goal),
            onClose: {}, onEdit: {}
        )
        .background(Palette.ground)
    }
}

#Preview("Loaded") { SavingsPreview(state: .loaded) }
#Preview("Reached") { SavingsPreview(state: .loaded, goal: SeedLedger.reachedGoalID) }
#Preview("Loading") { SavingsPreview(state: .loading) }
#Preview("Empty: goal was removed") { SavingsPreview(state: .empty) }
#Preview("Failed") { SavingsPreview(state: .failed) }
#endif
