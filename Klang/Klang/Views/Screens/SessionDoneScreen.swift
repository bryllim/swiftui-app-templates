import SwiftUI

/// The end of a session: the Mass at full heat, cooling while you read what you moved.
struct SessionDoneScreen: View {
    let viewModel: SessionReportViewModel
    var close: () -> Void = {}
    @State private var isCooling = false
    @State private var arrivals = 0
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                DoneSkeleton()
            case .empty:
                EmptyPanel(title: "Not in the log", message: "This session has been deleted.", state: .cold,
                           actionTitle: "Back to today", action: close)
            case .failed(let failure):
                FailurePanel(failure: failure) { await viewModel.load() }
                    .overlay(alignment: .topLeading) { IconButton(icon: .chevronDown, label: "Back to today", action: close).padding(.leading, 14) }
            case .loaded(let report):
                loaded(report)
            }
        }
        .foregroundStyle(palette.ink.color)
        .background { Ground() }
        .task { await viewModel.load() }
    }

    private func loaded(_ report: SessionReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MassView(state: isCooling ? .resting : .hot, diameter: 216).frame(maxWidth: .infinity).padding(.top, 46).padding(.bottom, 62)
                Text(report.session.name).type(.label).foregroundStyle(palette.inkSoft.color)
                total(report)
                ReportFigures(report: report).padding(.top, 26)
                SetList(report: report).padding(.top, 44)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PrimaryButton(title: "Done", action: close).padding(.horizontal, 20).padding(.bottom, 10)
                .background { Fade().padding(.top, -40) }
        }
        .onAppear { arrivals += 1 }
        .sensoryFeedback(.success, trigger: arrivals)
        .task {
            // At full heat for a moment, and then it goes the way of any hot metal.
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { withAnimation(motion.cool) { isCooling = true } }
        }
    }

    /// The number is lit by the weight above it, and loses that light as it cools.
    private func total(_ report: SessionReport) -> some View {
        let unit = report.preferences.unit, total = WeightFormat.total(kilograms: report.session.volumeInKilograms, in: unit)
        let figure = Text(total).font(TypeStyle.font(size: 68, isTabular: false)).tracking(-2.8)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            figure.overlay {
                figure.foregroundStyle(LinearGradient(colors: [Heat.color(palette.isBright ? 0.5 : 0.88), Heat.color(0.6).opacity(0)],
                                                      startPoint: .init(x: 0.5, y: 0.15), endPoint: .init(x: 0.5, y: 0.8)))
                    .opacity(isCooling ? 0 : 1)
            }
            Text(unit.symbol).type(.figure).foregroundStyle(palette.inkSoft.color)
        }
        .lineLimit(1).minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total) \(unit.name.lowercased()) moved")
    }
}

private struct DoneSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MassView(state: .cold, diameter: 216, isLive: false).frame(maxWidth: .infinity).padding(.top, 46).padding(.bottom, 62)
            Bone(width: 110, height: 14)
            Bone(width: 260, height: 52).padding(.top, 16)
            HStack { ForEach(0..<3, id: \.self) { _ in Bone(width: 70, height: 32).frame(maxWidth: .infinity, alignment: .leading) } }.padding(.top, 34)
        }
        .padding(.horizontal, 24)
        .loading()
    }
}

#Preview("Populated") {
    let context = AppContext.demo()
    let id = SeedData.make(now: Date(), calendar: .current).sessions.first?.id ?? UUID()
    return SessionDoneScreen(viewModel: SessionReportViewModel(sessionID: id, context: context))
}
#Preview("Loading") { SessionDoneScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.loading))) }
#Preview("Empty") { SessionDoneScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.empty))) }
#Preview("Error") { SessionDoneScreen(viewModel: SessionReportViewModel(sessionID: UUID(), context: .demo(.error))) }
