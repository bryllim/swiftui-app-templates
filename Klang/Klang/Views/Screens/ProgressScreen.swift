import SwiftUI

/// One lift at a time on graph paper. Swipe the names, drag across the paper.
struct ProgressScreen: View {
    let viewModel: ProgressViewModel
    var version = 0
    var goToStart: () -> Void = {}
    var startOver: () -> Void = {}
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                ProgressSkeleton()
            case .empty:
                EmptyPanel(title: "No progress to show yet", message: "Log a lift twice and its line starts here.",
                           state: .cold, actionTitle: "Go to today", action: goToStart)
            case .failed(let failure):
                FailurePanel(failure: failure, retry: { await viewModel.load() }, startOver: startOver)
            case .loaded(let histories):
                loaded(histories)
            }
        }
        .foregroundStyle(palette.ink.color)
        .task(id: version) { await viewModel.load() }
    }

    private func loaded(_ histories: [ExerciseHistory]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                names(histories)
                readout.padding(.horizontal, 24).padding(.top, 14)
                chart.padding(.top, 20)
                VStack(spacing: 6) {
                    ChoiceBar(options: ProgressRange.allCases.map { ($0, $0.title) }, selection: viewModel.range) { viewModel.show($0) }
                    ChoiceBar(options: ProgressMetric.allCases.map { ($0, $0.title) }, selection: viewModel.metric) { viewModel.show($0) }
                }
                .padding(.horizontal, 24).padding(.top, 14)
                if let selected = viewModel.selected { records(selected) }
            }
            .padding(.bottom, 44)
        }
        .scrollIndicators(.hidden)
    }

    private func names(_ histories: [ExerciseHistory]) -> some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal) {
                HStack(spacing: 22) {
                    ForEach(histories) { history in
                        let isSelected = history.id == viewModel.selected?.id
                        Button {
                            withAnimation(motion.move) {
                                viewModel.select(history.id)
                                scroller.scrollTo(history.id, anchor: .leading)
                            }
                        } label: {
                            Text(history.exercise.name).type(.title)
                                .foregroundStyle((isSelected ? palette.ink : palette.inkSoft).color)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(QuietStyle())
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .id(history.id)
                    }
                }
                .padding(.vertical, 4)
            }
            .contentMargins(.horizontal, 24, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
        .padding(.top, 8)
        .sensoryFeedback(.impact(weight: .medium), trigger: viewModel.selectedID)
    }

    @ViewBuilder private var readout: some View {
        let unit = viewModel.preferences.unit
        if let point = viewModel.focused {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(value(point)).font(TypeStyle.font(size: 76, isTabular: false)).tracking(-3.2)
                        .contentTransition(motion.isReduced ? .opacity : .numericText(value: point.kilograms))
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(unit.symbol).type(.figure).foregroundStyle(palette.inkSoft.color)
                    Spacer(minLength: 0)
                }
                Text(caption(point)).type(.label).foregroundStyle(palette.inkSoft.color).fixedSize(horizontal: false, vertical: true)
            }
            .animation(motion.swap, value: point.id)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(describe(point))
        }
    }

    @ViewBuilder private var chart: some View {
        if viewModel.points.isEmpty {
            HStack(alignment: .center, spacing: 24) {
                MassView(state: .cold, diameter: 96, isLive: false)
                Text(viewModel.selected?.points(for: viewModel.metric).isEmpty == true
                     ? "Done without added weight, so there is no \(viewModel.metric == .volume ? "volume" : "max") to draw. Your reps are below."
                     : "You haven’t trained this lately. Try a longer range.")
                    .type(.body)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 280, alignment: .leading)
        } else {
            ProgressChart(points: viewModel.points, metric: viewModel.metric, focusedIndex: viewModel.scrubbedIndex,
                          unit: viewModel.preferences.unit, calendar: viewModel.calendar, label: value, describe: describe) { viewModel.scrub(to: $0) }
                .frame(height: 290)
        }
    }

    private func value(_ point: ProgressPoint) -> String {
        let unit = viewModel.preferences.unit
        return viewModel.metric == .volume ? WeightFormat.total(kilograms: point.kilograms, in: unit)
            : WeightFormat.estimate(kilograms: point.kilograms, in: unit)
    }

    private func caption(_ point: ProgressPoint) -> String {
        let unit = viewModel.preferences.unit
        let day = DayFormat.dayAndMonth(point.date, calendar: viewModel.calendar)
        let set = "\(WeightFormat.text(point.bestSet.weight, in: unit)) × \(point.bestSet.reps)"
        var gain = ""
        if let change = viewModel.change, abs(change) >= 0.1, let first = viewModel.points.first {
            let amount = "\(WeightFormat.estimate(kilograms: abs(change), in: unit)) \(unit.symbol)"
            gain = ". \(change > 0 ? "Up" : "Down") \(amount) since \(DayFormat.dayAndMonth(first.date, calendar: viewModel.calendar))"
        }
        return (viewModel.metric == .estimatedMax ? "\(day), worked out from \(set)" : "\(day), top set \(set)") + gain
    }

    private func describe(_ point: ProgressPoint) -> String {
        "\(viewModel.metric.title) \(value(point)) \(viewModel.preferences.unit.name), \(caption(point))" + (point.isRecord ? ", record" : "")
    }

    @ViewBuilder private func records(_ history: ExerciseHistory) -> some View {
        if !history.records.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("Records").type(.title).accessibilityAddTraits(.isHeader)
                EngravedPlate(lines: history.records.map(line))
            }
            .padding(.horizontal, 24)
            .padding(.top, 40)
        }
    }

    private func line(_ record: ExerciseRecord) -> EngravedPlate.Line {
        let unit = viewModel.preferences.unit
        let day = DayFormat.dayAndMonth(record.set.completedAt, calendar: viewModel.calendar)
        let set = record.set.weight.isZero ? "no added weight" : "\(WeightFormat.number(record.set.weight, in: unit)) × \(record.set.reps)"
        return switch record.kind {
        case .heaviest: .init(title: record.kind.title, detail: "\(day), \(set)", value: WeightFormat.number(record.set.weight, in: unit), unit: unit.symbol)
        case .estimatedMax: .init(title: record.kind.title, detail: "\(day), \(set)",
                                  value: WeightFormat.estimate(kilograms: OneRepMax.estimate(record.set) ?? 0, in: unit), unit: unit.symbol)
        case .mostReps: .init(title: record.kind.title, detail: "\(day), \(set)", value: "\(record.set.reps)", unit: "reps")
        }
    }
}

/// The same paper, before the line is on it.
private struct ProgressSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 22) { Bone(width: 160, height: 24); Bone(width: 200, height: 24) }.frame(height: 44).padding(.top, 16)
            Bone(width: 220, height: 56).padding(.top, 34)
            Bone(width: 280, height: 14).padding(.top, 18)
            GraphPaper.blank.frame(height: 290).padding(.horizontal, -24).padding(.top, 24)
            HStack(spacing: 40) { ForEach(0..<3, id: \.self) { _ in Bone(height: 14) } }.padding(.top, 30)
            HStack(spacing: 40) { ForEach(0..<2, id: \.self) { _ in Bone(height: 14) } }.padding(.top, 36)
        }
        .padding(.horizontal, 24)
        .loading()
    }
}

#Preview("Populated") { ProgressScreen(viewModel: ProgressViewModel(context: .demo())).background { Ground() } }
#Preview("Loading") { ProgressScreen(viewModel: ProgressViewModel(context: .demo(.loading))).background { Ground() } }
#Preview("Empty") { ProgressScreen(viewModel: ProgressViewModel(context: .demo(.empty))).background { Ground() } }
#Preview("Error") { ProgressScreen(viewModel: ProgressViewModel(context: .demo(.error))).background { Ground() } }
