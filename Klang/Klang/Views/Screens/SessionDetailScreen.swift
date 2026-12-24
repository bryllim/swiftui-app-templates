import SwiftUI

/// One past session: the weight of it, how it went from start to finish, and every set. Lives in a sheet.
struct SessionDetailScreen: View {
    @State var viewModel: SessionReportViewModel
    var changed: () -> Void = {}
    @State private var selected: LoggedSet.ID?
    @Environment(\.motion) private var motion
    @Environment(\.palette) private var palette
    @Environment(\.closeSheet) private var closeSheet

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                ReportSkeleton()
            case .empty:
                EmptyPanel(title: "Not in the log", message: "This session has been deleted.",
                           state: .cold, actionTitle: "Close", action: closeSheet.action)
            case .failed(let failure):
                FailurePanel(failure: failure) { await viewModel.load() }
            case .loaded(let report):
                loaded(report)
            }
        }
        .foregroundStyle(palette.ink.color)
        .task { await viewModel.load() }
    }

    private func loaded(_ report: SessionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SheetHeader(title: report.session.name)
                Text(DayFormat.full(report.session.startedAt, calendar: viewModel.calendar)).type(.label).foregroundStyle(palette.inkSoft.color).padding(.top, 4)
                reading(report).padding(.top, 24)
                SessionTrace(report: report, selected: selected) { id in withAnimation(motion.swap) { selected = id } }.padding(.top, 18)
                ReportFigures(report: report).padding(.top, 26)
                SetList(report: report, selected: selected).padding(.top, 40)
                if let notice = viewModel.notice { NoticeLine(text: notice).padding(.top, 12) }
                ConfirmButton(title: "Delete session", question: "Press again to delete it") {
                    Task {
                        guard await viewModel.delete() else { return }
                        changed()
                        closeSheet()
                    }
                }
                .padding(.top, 26)
            }
            .sheetPage()
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    /// The total, or the set under the finger.
    private func reading(_ report: SessionReport) -> some View {
        let unit = report.preferences.unit
        let entry = report.session.exercises.first { $0.sets.contains { $0.id == selected } }
        let set = entry?.sets.first { $0.id == selected }
        let number = set.map { $0.weight.isZero ? "\($0.reps)" : "\(WeightFormat.number($0.weight, in: unit)) × \($0.reps)" }
            ?? WeightFormat.total(kilograms: report.session.volumeInKilograms, in: unit)
        return VStack(alignment: .leading, spacing: 2) {
            Text(number).type(.reading).lineLimit(1).minimumScaleFactor(0.5).contentTransition(motion.isReduced ? .opacity : .numericText())
            Text(entry.map { set?.weight.isZero == true ? "\($0.exercise.name), reps" : "\($0.exercise.name), \(unit.symbol)" } ?? "\(unit.symbol) moved")
                .type(.label).foregroundStyle(palette.inkSoft.color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(WeightFormat.total(kilograms: report.session.volumeInKilograms, in: unit)) \(unit.name.lowercased()) moved")
    }
}

/// Everything about a session that is not its weight: how long, how many sets, and against last time.
struct ReportFigures: View {
    let report: SessionReport
    @Environment(\.palette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 0) { figures(isWide: true) }
            VStack(alignment: .leading, spacing: 16) { figures(isWide: false) }
        }
    }

    @ViewBuilder private func figures(isWide: Bool) -> some View {
        ForEach(Array(values.enumerated()), id: \.offset) { index, item in
            if isWide, index > 0 { Spacer(minLength: 16) }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.value).type(.total)
                Text(item.caption).type(.small).foregroundStyle(palette.inkSoft.color)
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }

    private var values: [(value: String, caption: String)] {
        let unit = report.preferences.unit, sets = report.session.allSets.count
        var values = [(DurationFormat.words(report.session.duration), "start to finish"), ("\(sets)", sets == 1 ? "set" : "sets")]
        if report.recordCount > 0 { values.append(("\(report.recordCount)", report.recordCount == 1 ? "record" : "records")) }
        if let change = report.volumeChange, abs(change) >= 0.5 {
            values.append(("\(WeightFormat.total(kilograms: abs(change), in: unit)) \(unit.symbol)", "\(change > 0 ? "more" : "less") than last"))
        }
        return values
    }
}

private struct ReportSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bone(width: 200, height: 24).padding(.top, 10)
            Bone(width: 150, height: 14).padding(.top, 14)
            Bone(width: 190, height: 36).padding(.top, 34)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach([80.0, 80, 74, 80, 60, 56, 60, 92, 90, 92, 40, 40], id: \.self) { height in
                    Bone(width: 3, height: height).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 110, alignment: .bottom).padding(.top, 40)
            HStack { ForEach(0..<3, id: \.self) { _ in Bone(width: 70, height: 32).frame(maxWidth: .infinity, alignment: .leading) } }.padding(.top, 48)
            ForEach([130.0, 170], id: \.self) { width in
                Bone(width: width, height: 18).padding(.top, 40)
                ForEach(0..<3, id: \.self) { _ in Bone(width: 150, height: 16).padding(.top, 24) }
            }
        }
        .sheetPage()
        .frame(maxHeight: .infinity, alignment: .top)
        .loading()
    }
}

#Preview("Populated") {
    let context = AppContext.demo()
    let id = SeedData.make(now: Date(), calendar: .current).sessions.first?.id ?? UUID()
    return SessionDetailScreen(viewModel: SessionReportViewModel(sessionID: id, context: context))
}
#Preview("Loading") { SessionDetailScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.loading))) }
#Preview("Empty") { SessionDetailScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.empty))) }
#Preview("Error") { SessionDetailScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.error))) }
