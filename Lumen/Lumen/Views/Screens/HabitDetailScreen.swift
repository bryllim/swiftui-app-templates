import SwiftUI

/// One habit by its own light: twelve weeks of it as a curve, what that comes to in a
/// sentence, and the notes made along the way.
struct HabitDetailScreen: View {
    var model: HabitDetailViewModel
    /// What today shows of the habit, so that its placeholder is the right size.
    var known: HomeHabit?
    /// Called once the screen has finished leaving.
    var onClosed: () -> Void

    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var arrival: Double = 0
    @State private var pull: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            bar
            LoadingStage(isLoading: model.state.isLoading) {
                ScrollView { HabitDetailSkeleton(known: known).padding(.bottom, Metrics.wide) }.scrollDisabled(true)
            } content: {
                switch model.state {
                case .loading:
                    EmptyView()
                case .empty:
                    StateMessage(state: .fading, title: "This habit is gone", message: "It was deleted, along with its history.",
                                 actionTitle: "Back", action: close)
                case .failed(let failure):
                    StateMessage(failure: failure, retry: model.retry)
                case .loaded(let content):
                    ScrollView { loaded(content).padding(.bottom, Metrics.wide) }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Room(brightness: (model.state.value?.progress ?? 0) * 0.5, warmth: model.state.value?.warmth ?? 0.5, height: 0.3) }
        .notice(model.notice, onDismiss: model.dismissNotice)
        .opacity(arrival)
        .offset(x: pull)
        .overlay(alignment: .leading) { backSwipe }
        .task { await model.observe() }
        .onAppear { withAnimation(environment.motion(Motion.travel)) { arrival = 1 } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private func loaded(_ content: HabitDetailContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Metrics.small) {
                Text(content.name).textStyle(.display).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                Text(content.schedule).textStyle(.body).foregroundStyle(palette.textQuiet.color)
            }
            .padding(.top, Metrics.small)
            LightCurve(content: content, focused: model.focusedDay, onFocus: model.select)
                .modifier(CurveAccessibility(model: model, content: content))
                .padding(.top, Metrics.wide)
            reading(content).padding(.top, Metrics.medium)
            VStack(alignment: .leading, spacing: 10) {
                Text(content.trend).textStyle(.heading).foregroundStyle(palette.text.color)
                Text(content.record).textStyle(.body).foregroundStyle(palette.textQuiet.color)
            }
            .accessibilityElement(children: .combine)
            .padding(.top, Metrics.wide)
            NotesSection(content: content, model: model).padding(.top, Metrics.wide)
            VStack(spacing: 0) {
                LineRow("See its whole year") {
                    (router.yearChoice, router.tab) = (content.id, .year)
                    close()
                }
                LineRow(content.isPaused ? "Resume" : "Pause") { Task { await model.togglePause() } }
                LineRow("Delete") { router.sheet = .confirmDelete(content.id, name: content.name, days: content.totalLit) }
            }
            .padding(.top, Metrics.wide)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.margin)
        .animation(environment.motion(Motion.fade), value: content)
    }

    /// The day picked out on the curve, and the chance to put it right.
    private func reading(_ content: HabitDetailContent) -> some View {
        let day = model.focusedDay ?? content.today
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Metrics.medium))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(day == content.today ? "Today" : Wording.fullDate(day)).textStyle(.body).foregroundStyle(palette.text.color)
                Text(content.readings[day] ?? "").textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            if model.canToggleFocusedDay {
                let isLit = content.mark(on: day) == .lit
                Button(isLit ? "Undo" : "Mark done") {
                    isLit ? haptics?.putOut() : haptics?.caught()
                    Task { await model.toggleFocusedDay() }
                }
                .textStyle(.body)
                .foregroundStyle(palette.text.color)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target)
                .buttonStyle(PressStyle())
                .accessibilityLabel(isLit ? "Mark this day as not done" : "Mark this day as done")
            }
        }
        .frame(minHeight: 52)
    }

    private var bar: some View {
        HStack {
            IconButton(icon: .back, label: "Back", action: close)
            Spacer()
            if model.state.value != nil {
                IconButton(icon: .edit, label: "Edit habit") { router.sheet = .edit(model.habitID) }
            }
        }
        .padding(.horizontal, Metrics.margin - 12)
        .padding(.top, Metrics.small)
    }

    /// The system's edge swipe only exists inside a navigation bar, so this stands in for it.
    private var backSwipe: some View {
        Color.clear
            .frame(width: 18)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .onChanged { pull = max($0.translation.width, 0) }
                .onEnded { value in
                    if value.predictedEndTranslation.width > 160 {
                        withAnimation(environment.motion(Motion.travel), completionCriteria: .logicallyComplete) {
                            pull = 500
                        } completion: { onClosed() }
                    } else {
                        withAnimation(environment.motion(Motion.settle)) { pull = 0 }
                    }
                })
            .accessibilityHidden(true)
    }

    private func close() {
        withAnimation(environment.motion(Motion.travel), completionCriteria: .logicallyComplete) {
            arrival = 0
        } completion: { onClosed() }
    }
}

/// Lets the curve be read, and put right, a day or a week at a time.
private struct CurveAccessibility: ViewModifier {
    var model: HabitDetailViewModel
    var content: HabitDetailContent

    func body(content view: Content) -> some View {
        let day = model.focusedDay ?? content.today
        view
            .accessibilityElement()
            .accessibilityLabel("The last twelve weeks")
            .accessibilityValue("\(Wording.fullDate(day)), \(content.readings[day] ?? "")")
            .accessibilityAdjustableAction { model.step(by: $0 == .increment ? 1 : -1) }
            .accessibilityAction(named: "Back a week") { model.step(by: -7) }
            .accessibilityAction(named: "Forward a week") { model.step(by: 7) }
    }
}

private struct NotesSection: View {
    var content: HabitDetailContent
    @Bindable var model: HabitDetailViewModel

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.medium) {
            HStack(alignment: .bottom) {
                LineTextField(prompt: "Add a note", text: $model.noteDraft, style: .body, axis: .vertical)
                if model.canAddNote {
                    IconButton(icon: .plus, label: "Save note") { Task { await model.addNote() } }
                }
            }
            ForEach(content.notes) { note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.text).textStyle(.body).foregroundStyle(palette.text.color)
                    Text(note.date).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAction(named: "Delete note") { Task { await model.deleteNote(note.id) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { HabitDetailScreen(model: $0.detail($0.sampleHabitID), onClosed: {}) } }
#Preview("Loading") { PreviewStage(.loading) { HabitDetailScreen(model: $0.detail($0.sampleHabitID), onClosed: {}) } }
#Preview("Gone") { PreviewStage(.empty) { HabitDetailScreen(model: $0.detail($0.sampleHabitID), onClosed: {}) } }
#Preview("Failed") { PreviewStage(.error) { HabitDetailScreen(model: $0.detail($0.sampleHabitID), onClosed: {}) } }
#endif
