import SwiftUI

/// The session's lifts in order, dim except for the one you are on. Jump to any of them, or stop here.
struct RunningOrder: View {
    let viewModel: LiveSessionViewModel
    let finish: () async -> Void
    let finishEarly: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeader(title: viewModel.state.value?.session.name ?? "All lifts")
                if let active = viewModel.state.value {
                    Text(progress(active.session)).type(.label).foregroundStyle(palette.inkSoft.color).padding(.top, 4).padding(.bottom, 16)
                    ForEach(Array(active.session.exercises.enumerated()), id: \.element.id) { index, entry in
                        OrderRow(entry: entry, isCurrent: index == active.exerciseIndex, unit: viewModel.preferences.unit) {
                            viewModel.selectExercise(at: index)
                            closeSheet()
                        }
                    }
                }
            }
            .sheetPage()
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .foregroundStyle(palette.ink.color)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            if let notice = viewModel.notice { NoticeLine(text: notice) }
            if viewModel.canUndo {
                TextButton(title: "Undo last set", icon: .undo, isQuiet: true) {
                    viewModel.undoLastSet()
                    closeSheet()
                }
            }
            if viewModel.state.value?.session.isComplete == true {
                SlideToFinish(action: finish)
            } else {
                PrimaryButton(title: "Finish early", action: finishEarly)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .background { Fade(surface: palette.raised).padding(.top, -34) }
    }

    private func progress(_ session: Session) -> String {
        let done = session.allSets.count, all = session.exercises.reduce(0) { $0 + max($1.targetSets, $1.sets.count) }
        return "\(done) of \(all) sets done"
    }
}

private struct OrderRow: View {
    let entry: SessionExercise
    let isCurrent: Bool
    let unit: WeightUnit
    let select: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        Button(action: select) {
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.exercise.name).type(.row).foregroundStyle((isCurrent ? palette.ink : palette.inkSoft).color)
                    Text(detail).type(.label).foregroundStyle(palette.inkSoft.color)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                SetMarks(done: entry.sets.count, target: entry.targetSets, isCurrent: isCurrent, height: 20)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .leading) {
                if isCurrent { Capsule().fill(palette.ink.color).frame(width: 14, height: 1.5).offset(x: -24) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.exercise.name)
        .accessibilityValue("\(entry.sets.count) of \(entry.targetSets) sets")
        .accessibilityAddTraits(isCurrent ? [.isSelected, .isButton] : .isButton)
        .accessibilityHint(entry.isComplete ? "Adds one more set" : "Goes to this lift")
        .accessibilityAction(.default, select)
    }

    /// What has been done, or what is planned when nothing has.
    private var detail: String {
        guard let last = entry.sets.last else { return "\(entry.targetSets) × \(entry.targetReps)" }
        let reps = entry.sets.map { "\($0.reps)" }.joined(separator: ", ")
        return last.weight.isZero ? "\(reps) reps" : "\(WeightFormat.text(last.weight, in: unit)) × \(reps)"
    }
}

/// Stopping with sets left. Says exactly what each choice does.
struct FinishEarly: View {
    let session: Session?
    let finish: () async -> Void
    let discard: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: "Finish early")
                Text(message).type(.body).padding(.bottom, 6)
                if let session, hasSets {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(session.exercises) { entry in
                            HStack(spacing: 14) {
                                Text(entry.exercise.name).type(.label).foregroundStyle(palette.inkSoft.color)
                                Spacer(minLength: 0)
                                SetMarks(done: entry.sets.count, target: entry.targetSets, isCurrent: false, height: 16)
                            }
                        }
                    }
                    .padding(.bottom, 10)
                    .accessibilityHidden(true)
                    SlideToFinish(title: "Slide to finish early", spoken: "Finish early and save", action: finish)
                }
                HStack {
                    TextButton(title: "Keep lifting", action: closeSheet.action)
                    Spacer(minLength: 20)
                    ConfirmButton(title: "Discard session", question: "Press again to discard", action: discard)
                }
            }
            .sheetPage()
        }
        .foregroundStyle(palette.ink.color)
    }

    private var hasSets: Bool { !(session?.allSets.isEmpty ?? true) }

    private var message: String {
        guard let session, hasSets else { return "You haven’t logged a set yet, so there is nothing to save." }
        let done = session.allSets.count
        let left = session.exercises.reduce(0) { $0 + max(0, $1.targetSets - $1.sets.count) }
        return "\(done) \(done == 1 ? "set" : "sets") done, \(left) to go. What you have done will be saved."
    }
}

#Preview("Running order") {
    let model = LiveSessionViewModel(context: .demo(active: .demo()))
    return RunningOrder(viewModel: model, finish: {}, finishEarly: {}).task { await model.load() }
}
#Preview("Finish early") { FinishEarly(session: ActiveSession.demo().session, finish: {}, discard: {}) }
