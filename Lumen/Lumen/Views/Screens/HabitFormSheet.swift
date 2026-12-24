import SwiftUI

/// Adding a habit, or changing one. The disc at the top is the habit as home will show it.
struct HabitFormSheet: View {
    @State var model: HabitFormViewModel
    /// What today shows of the habit being edited, if anything.
    var known: HomeHabit?
    /// Called with a new habit once the sheet has gone, so its arrival is not hidden behind it.
    var onCreated: (Habit.ID) -> Void = { _ in }
    var onDismissed: () -> Void

    var body: some View {
        ScrollViewReader(content: sheet)
            .task { await model.load() }
    }

    private func sheet(_ scroller: ScrollViewProxy) -> some View {
        BottomSheet(title: model.isEditing ? "Edit habit" : "New habit", onDismissed: leave) {
            LoadingStage(isLoading: model.state.isLoading) {
                FormSkeleton(known: known)
            } content: {
                switch model.state {
                case .loading:
                    EmptyView()
                case .empty:
                    StateMessage(state: .fading, title: "This habit is gone", message: "It was deleted while you were away.",
                                 actionTitle: "Add a new one", isCompact: true) { Task { await model.startOver() } }
                case .failed(let failure):
                    StateMessage(failure: failure, isCompact: true, retry: model.retry)
                case .loaded(let draft):
                    HabitFormFields(draft: draft, model: model, scroller: scroller)
                }
            }
        } footer: {
            LoadingStage(isLoading: model.state.isLoading, isPart: true) {
                FormFooterSkeleton()
            } content: {
                if model.state.value != nil { FormFooter(model: model) }
            }
        }
    }

    private func leave() {
        onDismissed()
        if let id = model.createdID { onCreated(id) }
    }
}

private struct HabitFormFields: View {
    var draft: HabitDraft
    var model: HabitFormViewModel
    var scroller: ScrollViewProxy

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isNameFocused: Bool
    @FocusState private var isUnitFocused: Bool

    /// The part last scrolled to, kept in view until the draft changes or another takes over.
    @State private var kept: Spot?
    @State private var scrolling: Task<Void, Never>?

    /// The parts of the form it can scroll to.
    private enum Spot { case name, days, goal }

    private struct Heights: Equatable { var form: CGFloat, visible: CGFloat? }

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            VStack(spacing: 0) {
                DraftPreview(draft: draft)
                LineTextField(prompt: "Name", text: binding(\.name), axis: .vertical,
                              isWrong: model.problem == .name, alignment: .center, isOneParagraph: true, focus: $isNameFocused)
                    .id(Spot.name)
                note(.name).multilineTextAlignment(.center).padding(.top, Metrics.small)
            }
            VStack(spacing: 2) {
                Text(draft.part.name).textStyle(.body).foregroundStyle(palette.text.color)
                    .contentTransition(.opacity)
                    .accessibilityHidden(true)
                LightTrack(count: DayPart.allCases.count, index: part, label: "Time of day",
                           name: { DayPart.allCases[$0].name }, warmth: { $0 })
            }
            ChoiceGroup(title: "How often") {
                WordChoice(options: HabitDraft.Rhythm.allCases, selection: binding(\.rhythm), title: title)
                rhythmDetail.id(Spot.days)
                note(.days)
            }
            ChoiceGroup(title: "What counts as done") {
                WordChoice(options: [Measure.once, .counted], selection: measure) { $0 == .once ? "Doing it" : "Reaching a number" }
                if draft.isCounted { goalDetail.id(Spot.goal) }
            }
        }
        .animation(environment.motion(Motion.settle), value: draft)
        .animation(environment.motion(Motion.settle), value: model.problem)
        .onChange(of: draft) { old, new in
            kept = nil
            scrolling?.cancel()
            if new.isCounted, !old.isCounted { reveal(.goal) }
        }
        .onChange(of: model.refusals) { pointOutProblem() }
        .onChange(of: isNameFocused) { _, isFocused in if isFocused { reveal(.name) } }
        .onChange(of: isUnitFocused) { _, isFocused in if isFocused { reveal(.goal) } }
        // A row or a message joining the form and the keyboard rising both move things after
        // the first scroll, so it is made good each time.
        .onGeometryChange(for: Heights.self) {
            Heights(form: $0.size.height, visible: $0.bounds(of: .scrollView)?.height)
        } action: { _ in
            if let kept { reveal(kept) }
        }
    }

    // MARK: Problems

    @ViewBuilder
    private func note(_ problem: HabitFormProblem) -> some View {
        if model.problem == problem {
            Text(problem.message).textStyle(.caption).foregroundStyle(palette.text.color)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        }
    }

    /// Goes to what is missing and, if it is written, hands it the keyboard.
    private func pointOutProblem() {
        guard let problem = model.problem else { return }
        AccessibilityNotification.Announcement(problem.message).post()
        switch problem {
        case .name:
            isNameFocused = true
            reveal(.name)
        case .days:
            reveal(.days)
        case .unit:
            isUnitFocused = true
            reveal(.goal)
        case .storage:
            break
        }
    }

    /// Scrolls to the middle of the sheet, or as near as it goes, which is always clear of the
    /// button. Goes a second time once the sheet has stopped growing, because while it grows
    /// there is not yet anywhere to scroll to.
    private func reveal(_ spot: Spot) {
        kept = spot
        scrolling?.cancel()
        scrolling = Task {
            scroll(to: spot)
            try? await Task.sleep(for: .seconds(Motion.settleDuration))
            if !Task.isCancelled { scroll(to: spot) }
        }
    }

    private func scroll(to spot: Spot) {
        withAnimation(environment.motion(Motion.settle)) { scroller.scrollTo(spot, anchor: .center) }
    }

    // MARK: How often

    @ViewBuilder
    private var rhythmDetail: some View {
        switch draft.rhythm {
        case .daily:
            EmptyView()
        case .chosen:
            HStack(spacing: 0) {
                ForEach(Weekday.week(startingOn: model.firstWeekday)) { day in
                    let isOn = draft.weekdays.contains(day)
                    choice(Wording.initial(day), label: Wording.name(day), isOn: isOn) {
                        if isOn { $0.weekdays.remove(day) } else { $0.weekdays.insert(day) }
                    }
                }
            }
        case .weekly:
            HStack(spacing: 0) {
                ForEach(1...7, id: \.self) { times in
                    choice("\(times)", label: Wording.schedule(.timesPerWeek(times), firstWeekday: model.firstWeekday),
                           isOn: draft.timesPerWeek == times) { $0.timesPerWeek = times }
                }
            }
        }
    }

    private func choice(_ title: String, label: String, isOn: Bool, change: @escaping (inout HabitDraft) -> Void) -> some View {
        Button {
            haptics?.tick()
            model.edit(change)
        } label: {
            Text(title).textStyle(.body)
                .foregroundStyle(isOn ? palette.onFill.color : palette.textQuiet.color)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(4)
                .frame(width: 38, height: 38)
                .background { Circle().fill(palette.fill.color).opacity(isOn ? 1 : 0) }
                .frame(maxWidth: .infinity, minHeight: Metrics.target)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func title(_ rhythm: HabitDraft.Rhythm) -> String {
        switch rhythm {
        case .daily: "Every day"
        case .chosen: "Some days"
        case .weekly: "Times a week"
        }
    }

    // MARK: What counts

    private enum Measure: Hashable, Identifiable {
        case once, counted
        var id: Self { self }
    }

    private var measure: Binding<Measure> {
        Binding { draft.isCounted ? .counted : .once } set: { value in model.edit { $0.isCounted = value == .counted } }
    }

    private var goalDetail: some View {
        // Side by side, the largest text would leave the unit no room to be read.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.small))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Metrics.medium))
        return layout {
            HStack(spacing: 0) {
                step(.minus, by: -1, isOn: draft.amount > Goal.range.lowerBound)
                Text("\(draft.amount)").textStyle(.title).foregroundStyle(palette.text.color)
                    .contentTransition(.numericText(value: Double(draft.amount)))
                    .frame(minWidth: 46)
                step(.plus, by: 1, isOn: draft.amount < Goal.range.upperBound)
            }
            .fixedSize()
            .offset(x: -11)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Amount")
            .accessibilityValue("\(draft.amount)")
            .accessibilityAdjustableAction { direction in model.edit { $0.amount += direction == .increment ? 1 : -1 } }
            VStack(alignment: .leading, spacing: Metrics.small) {
                LineTextField(prompt: "Glasses, minutes", text: binding(\.unit), style: .body,
                              isWrong: model.problem == .unit, focus: $isUnitFocused)
                    // It is read mid-sentence: "5 of 8 glasses".
                    .textInputAutocapitalization(.never)
                note(.unit)
            }
        }
        .transition(.opacity)
    }

    private func step(_ icon: Icon, by change: Int, isOn: Bool) -> some View {
        Button {
            haptics?.tick()
            model.edit { $0.amount += change }
        } label: {
            IconView(icon, size: 20).foregroundStyle(palette.text.color)
                .frame(width: Metrics.target, height: Metrics.target)
                .opacity(isOn ? 1 : 0.35)
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
        .disabled(!isOn)
    }

    // MARK: Bindings

    private var part: Binding<Int> {
        Binding { DayPart.allCases.firstIndex(of: draft.part) ?? 0 } set: { index in model.edit { $0.part = DayPart.allCases[index] } }
    }

    private func binding<Value>(_ path: WritableKeyPath<HabitDraft, Value>) -> Binding<Value> {
        Binding { draft[keyPath: path] } set: { value in model.edit { $0[keyPath: path] = value } }
    }
}

/// The habit's disc as it will be: its temperature, and points round the edge when it is
/// counted. Counted habits are shown part way, because that is what sets them apart.
struct DraftPreview: View {
    var draft: HabitDraft

    static let diameter: CGFloat = 116
    /// How far the light may spread before the sheet's edge would cut it.
    private static let reach: CGFloat = 40
    private static let share = 0.625

    var body: some View {
        ZStack {
            LightDisc(diameter: Self.diameter, warmth: draft.part.warmth, level: draft.isCounted ? Self.share : 1, filling: .phase)
            if draft.isCounted {
                DialMarks(goal: draft.amount, value: (Double(draft.amount) * Self.share).rounded(), radius: Self.diameter / 2 + 13,
                          warmth: draft.part.warmth, isHeld: false)
                    .transition(.opacity)
            }
        }
        // The marks reach past the disc, and nothing below should move when they appear.
        .frame(width: Self.diameter, height: Self.diameter)
        .modifier(Surround())
        .accessibilityHidden(true)
    }

    /// The space round the disc, which its light fades out in.
    struct Surround: ViewModifier {
        func body(content: Content) -> some View {
            content
                .padding(reach)
                .mask {
                    RadialGradient(colors: [.black, .clear], center: .center,
                                   startRadius: diameter / 2 + 16, endRadius: diameter / 2 + reach)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, -Metrics.small)
        }
    }
}

private struct FormFooter: View {
    var model: HabitFormViewModel

    @Environment(\.palette) private var palette
    @Environment(\.dismissSheet) private var dismissSheet
    @Environment(\.haptics) private var haptics

    var body: some View {
        VStack(spacing: Metrics.small) {
            // Only what the form itself cannot put right. The rest is said beside each field.
            if model.problem == .storage {
                Text(HabitFormProblem.storage.message).textStyle(.caption).foregroundStyle(palette.text.color)
                    .multilineTextAlignment(.center)
            }
            Button(model.isEditing ? "Save" : "Add habit") {
                Task {
                    if await model.save() {
                        haptics?.caught()
                        dismissSheet()
                    } else {
                        haptics?.refused()
                    }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(model.isSaving || (model.isEditing && !model.hasChanges))
        }
        .padding(.vertical, Metrics.small)
    }
}

#if DEBUG
#Preview("Create") { PreviewStage(.loaded) { HabitFormSheet(model: $0.form(.create), onDismissed: {}) } }
#Preview("Loading") { PreviewStage(.loading) { HabitFormSheet(model: $0.form(.create), onDismissed: {}) } }
#Preview("Edit") {
    PreviewStage(.loaded, scheme: .light) { HabitFormSheet(model: $0.form(.edit($0.sampleHabitID)), onDismissed: {}) }
}
#Preview("Failed") { PreviewStage(.error) { HabitFormSheet(model: $0.form(.create), onDismissed: {}) } }
#endif
