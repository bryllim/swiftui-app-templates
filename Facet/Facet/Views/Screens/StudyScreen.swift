import SwiftUI

/// One word at a time.
struct StudyScreen: View {
    @State var model: StudyViewModel
    /// Opens the choice of modes, for pictures.
    var showsModes = false
    var typed = ""
    var close: () -> Void

    @State private var isChoosingMode = false
    @Environment(\.self) private var environment

    var body: some View {
        ZStack {
            page.hiddenFromVoiceOver(isChoosingMode)
            if isChoosingMode { StudyModesSheet(model: model) { isChoosingMode = false } }
        }
        .task {
            await model.load()
            if showsModes { isChoosingMode = true }
        }
        .onDisappear { model.leave() }
        .accessibilityAction(.escape, close)
    }

    private var page: some View {
        ZStack {
            switch model.state {
            case .loading: StudySkeleton().transition(.focus)
            case .empty:
                StateMessage(stone: StoneLook(choice: model.stone, share: 1, mood: .brilliant), title: "Nothing due",
                             message: "Every card in this deck can wait.", actionTitle: "Done", action: close).transition(.focus)
            case .loaded(let session):
                if let summary = model.summary {
                    StudyFinish(summary: summary, stone: model.stone, done: close).transition(.focus)
                } else {
                    StudyStage(model: model, session: session, typed: typed).transition(.focus)
                }
            case .failed(let failure): FailureMessage(failure: failure) { await model.retry() }.transition(.focus)
            }
        }
        .overlay(alignment: .top) { controls }
        .animation(environment.motion(Motion.focus), value: model.summary)
        .animation(environment.motion(Motion.focus), value: model.state.kind)
    }

    private var controls: some View {
        HStack(spacing: 0) {
            IconButton(icon: .close, label: "Stop reviewing", action: close)
            Spacer()
            IconButton(icon: .undo, label: "Undo the last answer") { Task { await model.undo() } }
                .opacity(model.canUndo ? 1 : 0)
                .disabled(!model.canUndo)
                .accessibilityHidden(!model.canUndo)
                .animation(Motion.focus, value: model.canUndo)
            if model.state.value != nil, model.summary == nil {
                IconButton(icon: model.mode.icon, label: "How to answer") { isChoosingMode = true }
                    .accessibilityValue(Wording.mode(model.mode).name)
                    .transition(.focus)
            }
        }
        .padding(.horizontal, Metrics.margin - 10)
    }
}

private struct StudySkeleton: View {
    var body: some View {
        Skeleton(label: "Loading your cards") {
            VStack(spacing: 10) {
                StoneView(look: .mascot(.waiting), diameter: 74, isTouchable: false).padding(.top, Metrics.small)
                SkeletonText("18 left", .caption)
                Spacer()
                SkeletonBar(width: 230, height: 62)
                Spacer()
                SkeletonBar(width: nil, height: 56).padding(.horizontal, Metrics.margin).padding(.bottom, Metrics.medium)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

#if DEBUG
#Preview("Question") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#Preview("Question, light") { PreviewStage(.loaded, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#Preview("Answer") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute, opening: .answer)) {} } }
#Preview("Answer, light") { PreviewStage(.loaded, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute, opening: .answer)) {} } }
#Preview("Choose") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute, mode: .choose)) {} } }
#Preview("Type, light") { PreviewStage(.loaded, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute, mode: .type)) {} } }
#Preview("Listen") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute, mode: .listen)) {} } }
#Preview("Modes") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute), showsModes: true) {} } }
#Preview("Finish") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.sampleRoute, opening: .finish)) {} } }
#Preview("Finish, light") { PreviewStage(.loaded, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute, opening: .finish)) {} } }
#Preview("Nothing due") { PreviewStage(.loaded) { app in StudyScreen(model: app.study(app.finishedRoute)) {} } }
#Preview("Loading") { PreviewStage(.loading) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#Preview("Error") { PreviewStage(.error) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { app in StudyScreen(model: app.study(app.sampleRoute)) {} } }
#endif
