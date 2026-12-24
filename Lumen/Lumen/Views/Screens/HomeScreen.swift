import SwiftUI

/// Today. Each habit is a light, and the room gets brighter as they come on.
struct HomeScreen: View {
    var model: HomeViewModel

    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        @Bindable var router = router
        LoadingStage(isLoading: model.state.isLoading) {
            HomeSkeleton(isList: router.isHomeList)
        } content: {
            switch model.state {
            case .loading:
                EmptyView()
            case .empty:
                StateMessage(state: .asleep, title: "No habits yet",
                             message: "Each habit is a light. Add one, then hold it on the days you do it.",
                             actionTitle: "Add a habit") { router.sheet = .create }
            case .failed(let failure):
                StateMessage(failure: failure, retry: model.retry) { router.sheet = .confirmStartOver }
            case .loaded(let content):
                VStack(spacing: 0) {
                    header(content)
                    HomeStage(content: content, model: model, isList: $router.isHomeList)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notice(model.notice, onDismiss: model.dismissNotice)
        .task { await model.observe() }
        .task(id: RolloverWatch(day: model.state.value?.day, isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            await model.waitForRollover()
        }
        .onChange(of: scenePhase) { _, phase in
            // Time zone, clock and date may all have moved while the app was away.
            if phase == .active { Task { await model.load() } }
        }
    }

    private func header(_ content: HomeContent) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title).textStyle(.heading).foregroundStyle(palette.text.color)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    Text(content.summary).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                        .contentTransition(.numericText())
                    if content.isEverythingLit {
                        LumenView(state: .awake, diameter: 9).allowsHitTesting(false)
                            .transition(.scale(scale: 0.2).combined(with: .opacity))
                    }
                }
                if let note = content.lateNote {
                    Text(note).textStyle(.caption).foregroundStyle(palette.textQuiet.color)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .animation(environment.motion(Motion.settle), value: content.summary)
            Spacer(minLength: Metrics.small)
            if !typeSize.isAccessibilitySize, !content.habits.isEmpty {
                IconButton(icon: router.isHomeList ? .disc : .rows, label: router.isHomeList ? "Show one at a time" : "Show as a list") {
                    haptics?.tick()
                    router.isHomeList.toggle()
                }
            }
            IconButton(icon: .plus, label: "Add a habit") { router.sheet = .create }
        }
        .modifier(HomeHeaderInsets())
    }
}

/// Restarts the rollover timer when the day changes or the app wakes.
private struct RolloverWatch: Hashable {
    var day: Day?
    var isActive: Bool
}

#if DEBUG
#Preview("Loaded") { PreviewStage(.loaded) { HomeScreen(model: $0.home) } }
#Preview("Light") { PreviewStage(.loaded, scheme: .light) { HomeScreen(model: $0.home) } }
#Preview("Loading") { PreviewStage(.loading) { HomeScreen(model: $0.home) } }
#Preview("Loading, light") { PreviewStage(.loading, scheme: .light) { HomeScreen(model: $0.home) } }
#Preview("Empty") { PreviewStage(.empty) { HomeScreen(model: $0.home) } }
#Preview("Failed") { PreviewStage(.error) { HomeScreen(model: $0.home) } }
#endif
