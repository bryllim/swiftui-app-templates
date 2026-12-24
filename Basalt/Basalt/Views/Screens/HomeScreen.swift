import Relief
import SwiftUI

/// The sand, the stone, and the time. Setting, running, resting and finishing are all this one place:
/// only the light, the rings and the words change.
struct HomeScreen: View {
    var model: FocusViewModel
    var router: Router

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(\.displayScale) private var displayScale
    @State private var hold = 0.0
    @State private var fingerAngle: Double?
    /// The rings on show, which chase the ones asked for.
    @State private var rings = 0.0
    @State private var crossing = 0.0
    @State private var isHelpShown = false
    @State private var helpEnding: Task<Void, Never>?
    @State private var isClearing = false
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var captionSize: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var bodySize: CGFloat = 17

    var body: some View {
        GeometryReader { proxy in
            let layout = StageLayout(size: CGSize(width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom),
                                     safeTop: proxy.safeAreaInsets.top, safeBottom: proxy.safeAreaInsets.bottom, text: text)
            ZStack(alignment: .topLeading) {
                stage(layout)
                words(layout)
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .ignoresSafeArea()
        }
        .onChange(of: phase, initial: true, follow)
        .onChange(of: model.dial.exact) { _, exact in
            guard phase == .setting else { return }
            withAnimation(environment.motion(Motion.follow)) { rings = exact }
        }
        .onChange(of: model.state.value == nil) { _, _ in raise() }
    }

    private var phase: FocusPhase { model.phase }

    /// What the words take up at this text size, so the sand can keep out of their way.
    private var text: StageText {
        let title = min(titleSize, TextStyle.title.spec.maximum), caption = min(captionSize, TextStyle.caption.spec.maximum)
        let button = min(bodySize, TextStyle.bodyStrong.spec.maximum)
        return StageText(header: (title + caption) * 1.2 + 2, line: max(title * 1.25, Metrics.target), foot: max(button * 1.25 + 24, Metrics.barHeight),
                         headerReach: Metrics.margin + caption * 7.7)
    }

    /// How long the session in the sand is.
    private var minutes: Int {
        if let finish = model.finish { return Int(finish.session.planned / 60) }
        if let running = model.running, !running.isRest { return Int(running.planned / 60) }
        return model.dial.minutes
    }

    private var mood: StoneMood {
        switch model.state {
        case .failed: .cracked
        case .loading, .empty: .settled
        case .loaded:
            switch phase {
            case .setting: .awake
            case .working: .working
            case .paused, .resting: .resting
            case .finished: .finished
            }
        }
    }

    // MARK: Sand

    private func stage(_ layout: StageLayout) -> some View {
        let isChoosing = router.isChoosingProject
        let scenes = SandScenes(layout: layout, pebble: model.project?.stone ?? .egg, isDark: palette.isDark, scale: max(displayScale, 2), minutes: minutes)
        return ZStack {
            SandStage(scenes: scenes, phase: phase, running: model.running, rings: rings, isClearing: isClearing, hold: hold,
                      fingerAngle: fingerAngle, time: model.time, crossing: crossing)
            // The stone is put away while a project is chosen, and leaves clean sand to read the names on.
            if isChoosing {
                Developed(picture: scenes.bare, fade: Motion.settle).transition(.opacity)
            } else {
                StoneControl(model: model, layout: layout, phase: phase, mood: mood, hold: $hold, fingerAngle: $fingerAngle, onAskForHelp: showHelp)
                    .disabled(model.state.value == nil)
                    .transition(.opacity)
            }
        }
        .hiddenFromVoiceOver(isChoosing || model.state.value == nil)
    }

    /// Brings the sand to where the new phase needs it.
    private func follow(_ old: FocusPhase, _ new: FocusPhase) {
        switch new {
        case .setting: raise()
        case .working:
            if old == .setting, rings > 0 { clear() } else { rings = 0 }
            showHelp()
        case .paused: break
        case .resting:
            withAnimation(environment.motion(Motion.sweep)) { rings = 0 }
            showHelp()
        case .finished:
            // One ended early was smoothed away under the finger that held it, and stays smooth.
            let isFull = model.finish?.session.isFull == true
            rings = isFull ? Double(model.finish?.session.minutes ?? 0) : 0
            crossing = 0
            withAnimation(environment.motion(Motion.crossing)) { crossing = 1 }
        }
    }

    /// The rings that showed the length settle from the outside in. Only then is the first one cut.
    private func clear() {
        haptics?.set()
        isClearing = true
        withAnimation(environment.motion(Motion.clear)) { rings = 0 } completion: { isClearing = false }
    }

    private func raise() {
        guard phase == .setting else { return }
        withAnimation(environment.motion(Motion.sweep)) { rings = model.state.value == nil ? 0 : Double(model.dial.minutes) }
    }

    private func showHelp() {
        withAnimation(environment.motion(Motion.settle)) { isHelpShown = true }
        // Only the latest hint's time counts, or a break begun at once would lose its own early.
        helpEnding?.cancel()
        helpEnding = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(environment.motion(Motion.settle)) { isHelpShown = false }
        }
    }

    // MARK: Words

    private func words(_ layout: StageLayout) -> some View {
        LoadingStage(isLoading: isLoading) {
            HomeWords(model: model, router: router, content: .outline, layout: layout, phase: .setting, isHelpShown: false, onChooseProject: {})
        } content: {
            loadedWords(layout)
        }
    }

    private var isLoading: Bool { if case .loading = model.state { true } else { false } }

    @ViewBuilder
    private func loadedWords(_ layout: StageLayout) -> some View {
        switch model.state {
        case .loading:
            Color.clear
        case .empty:
            FirstProject(layout: layout) { name in Task { await model.addProject(named: name) } }
        case .failed(let failure):
            UnderStone(layout: layout) {
                StateWords(failure: failure, retry: model.retry) { router.sheet = .startOver }
            }
        case .loaded(let content):
            ZStack {
                if router.isChoosingProject {
                    ProjectChooser(projects: content.projects, chosen: content.project.id, onChoose: choose, onNew: addProject) { setChoosing(false) }
                        .safeAreaPadding(.top, layout.safeTop).safeAreaPadding(.bottom, layout.safeBottom)
                        .accessibilityAction(.escape) { setChoosing(false) }
                        .transition(.blurFade)
                } else {
                    HomeWords(model: model, router: router, content: content, layout: layout, phase: phase, isHelpShown: isHelpShown,
                              onChooseProject: { setChoosing(true) })
                        .transition(.blurFade)
                }
            }
        }
    }

    private func setChoosing(_ isChoosing: Bool) {
        withAnimation(environment.motion(Motion.settle)) { router.isChoosingProject = isChoosing }
    }

    private func addProject() {
        setChoosing(false)
        router.sheet = .project(.create)
    }

    private func choose(_ id: Project.ID) {
        haptics?.press()
        setChoosing(false)
        Task { await model.choose(id) }
    }
}

#if DEBUG
#Preview("Home, dark") { PreviewStage(.loaded) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Home, light") { PreviewStage(.loaded, scheme: .light) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Loading") { PreviewStage(.loading) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Empty") { PreviewStage(.empty) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Empty, light") { PreviewStage(.empty, scheme: .light) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Error") { PreviewStage(.error) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Damaged") { PreviewStage(.damaged) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Damaged, light") { PreviewStage(.damaged, scheme: .light) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Error, light") { PreviewStage(.error, scheme: .light) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Working") { PreviewStage(.loaded, arguments: ["-run", "14:20"]) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Finished, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-finish", "25"]) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Choosing a project") { PreviewStage(.loaded, arguments: ["-screen", "choose"]) { HomeScreen(model: $0.focus, router: $0.router) } }
#Preview("Break, light") { PreviewStage(.loaded, scheme: .light, arguments: ["-rest", "3:12"]) { HomeScreen(model: $0.focus, router: $0.router) } }
#endif
