import SwiftUI

/// Today: the next session in the rotation, the week so far on a ring, and what there is to lift.
struct StartScreen: View {
    let viewModel: StartViewModel
    var version = 0
    var begin: () async -> Void = {}
    var resume: () -> Void = {}
    var open: (SheetRoute) -> Void = { _ in }
    @State private var firstRow: CGFloat = 600
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                StartSkeleton()
            case .empty:
                EmptyPanel(title: "Nothing planned yet", message: "Build a session from the lifts you do. It will be here, ready to start.",
                           state: .cold, actionTitle: "Build a session", action: { open(.routine(nil)) })
                    .overlay(alignment: .topTrailing) { settingsButton }
            case .failed(let failure):
                FailurePanel(failure: failure, retry: { await viewModel.load() }, startOver: { open(.startOver) })
            case .loaded(let content):
                loaded(content)
            }
        }
        .foregroundStyle(palette.ink.color)
        .task(id: version) { await viewModel.load() }
    }

    private var settingsButton: some View {
        IconButton(icon: .sliders, label: "Settings") { open(.settings) }.padding(.trailing, 14)
    }

    private func loaded(_ content: StartContent) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading(content)
                WeekGauge(week: content.week, unit: content.preferences.unit)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
                if let selected = viewModel.selected, content.active == nil {
                    lifts(selected, unit: content.preferences.unit).padding(.top, 6)
                }
                others(content).padding(.top, 40)
                if let last = content.last { lastSession(last, content: content).padding(.top, 34) }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 44)
            .coordinateSpace(name: ReadingPage.name)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { startBar(content) }
    }

    // MARK: Heading

    private func heading(_ content: StartContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(content.active == nil ? "Next up" : "In progress").type(.label).foregroundStyle(palette.inkSoft.color)
                Spacer()
                IconButton(icon: .sliders, label: "Settings") { open(.settings) }.padding(.trailing, -10)
            }
            let name = content.active?.session.name ?? viewModel.selected?.routine.name ?? ""
            VStack(alignment: .leading, spacing: 5) {
                Text(name).type(.display).lineLimit(2).minimumScaleFactor(0.55)
                    .accessibilityAddTraits(.isHeader)
                Text(summary(content)).type(.label).foregroundStyle(palette.inkSoft.color)
            }
            .id(name)
            .transition(motion.replacement)
        }
        .animation(motion.swap, value: viewModel.selected?.id)
    }

    private func summary(_ content: StartContent) -> String {
        if let active = content.active {
            guard let current = active.current, !active.session.isComplete else { return "Every set is done" }
            return "\(current.exercise.name), set \(current.sets.count + 1) of \(current.targetSets)"
        }
        return viewModel.selected?.routine.summary ?? ""
    }

    // MARK: Lists

    private func lifts(_ summary: RoutineSummary, unit: WeightUnit) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(summary.lifts.enumerated()), id: \.element.id) { index, lift in
                LiftRow(lift: lift, unit: unit)
                    .readingLine(start: firstRow)
                    .readingStart(index == 0 ? $firstRow : nil)
            }
        }
        .id(summary.id)
        .transition(motion.replacement)
        .animation(motion.swap, value: summary.id)
    }

    private func others(_ content: StartContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your sessions").type(.title).accessibilityAddTraits(.isHeader).padding(.bottom, 8)
            ForEach(content.routines) { summary in
                RoutineRow(summary: summary, isSelected: content.active == nil && summary.id == viewModel.selected?.id,
                           canSelect: content.active == nil, now: viewModel.now, calendar: viewModel.calendar,
                           select: { withAnimation(motion.swap) { viewModel.select(summary.id) } },
                           edit: { open(.routine(summary.id)) })
            }
            TextButton(title: "New session", icon: .plus) { open(.routine(nil)) }.padding(.top, 10)
        }
    }

    private func lastSession(_ session: Session, content: StartContent) -> some View {
        let unit = content.preferences.unit
        return Button { open(.session(session.id)) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Last session").type(.label).foregroundStyle(palette.inkSoft.color)
                    Text("\(session.name), \(DayFormat.relative(session.startedAt, now: viewModel.now, calendar: viewModel.calendar).lowercasedFirst)")
                        .type(.strong)
                    Text("\(WeightFormat.total(kilograms: session.volumeInKilograms, in: unit)) \(unit.symbol) in \(DurationFormat.words(session.duration))")
                        .type(.label).foregroundStyle(palette.inkSoft.color)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                IconView(.chevronRight, size: 18).foregroundStyle(palette.inkSoft.color)
            }
            .padding(.vertical, 16)
            .overlay(alignment: .top) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .accessibilityHint("Opens what you did")
    }

    // MARK: Start

    private func startBar(_ content: StartContent) -> some View {
        VStack(spacing: 6) {
            if let notice = viewModel.notice { NoticeLine(text: notice) }
            if content.active != nil {
                PrimaryButton(title: "Resume", action: resume)
                TextButton(title: "Discard session", isQuiet: true) { Task { await viewModel.discardActive() } }
            } else {
                PrimaryButton(title: "Start") { Task { await begin() } }
                    .accessibilityLabel("Start \(viewModel.selected?.routine.name ?? "")")
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .background { Fade().padding(.top, -40) }
    }
}

private struct RoutineRow: View {
    let summary: RoutineSummary
    let isSelected: Bool
    let canSelect: Bool
    let now: Date
    let calendar: Calendar
    let select: () -> Void
    let edit: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(summary.routine.name).type(.strong).multilineTextAlignment(.leading)
                        .foregroundStyle((isSelected || !canSelect ? palette.ink : palette.inkSoft).color)
                    Text(isSelected ? "Next up" : lastDone).type(.small).foregroundStyle(palette.inkSoft.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(QuietStyle())
            .disabled(!canSelect)
            .accessibilityHint(canSelect ? "Makes it the next session" : "")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            IconButton(icon: .pencil, label: "Edit \(summary.routine.name)", size: 20, action: edit)
                .foregroundStyle(palette.inkSoft.color).padding(.trailing, -10)
        }
        .overlay(alignment: .top) { Hairline() }
        .sensoryFeedback(.selection, trigger: isSelected) { _, selected in selected }
    }

    private var lastDone: String {
        summary.lastDone.map { DayFormat.relative($0, now: now, calendar: calendar) } ?? "Not done yet"
    }
}

/// The real ring, cold, with light travelling round it while the log is read.
private struct StartSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bone(width: 60, height: 14).frame(height: 44)
            Bone(width: 250, height: 32).padding(.top, 6)
            Bone(width: 190, height: 14).padding(.top, 14)
            IdleRing().frame(maxWidth: WeekGauge.width).frame(maxWidth: .infinity).padding(.top, 18)
            HStack(spacing: 34) { ForEach(0..<4, id: \.self) { _ in Bone(height: 26) } }.padding(.top, 20)
            ForEach([190.0, 220, 130], id: \.self) { width in Bone(width: width, height: 18).padding(.top, 32) }
        }
        .padding(.horizontal, 24)
        .loading()
    }
}

#Preview("Populated") { StartScreen(viewModel: StartViewModel(context: .demo())).background { Ground() } }
#Preview("Unfinished session") { StartScreen(viewModel: StartViewModel(context: .demo(active: .demo()))).background { Ground() } }
#Preview("Loading") { StartScreen(viewModel: StartViewModel(context: .demo(.loading))).background { Ground() } }
#Preview("Empty") { StartScreen(viewModel: StartViewModel(context: .demo(.empty))).background { Ground() } }
#Preview("Error") { StartScreen(viewModel: StartViewModel(context: .demo(.error))).background { Ground() } }
