import SkyEngine
import SwiftUI

/// The window. One place, one instant, one sentence, and the ruler that moves through time.
struct HomeScreen: View {
    var model: HomeViewModel
    var router: Router

    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics

    var body: some View {
        ZStack {
            switch model.state {
            case .loaded(let forecast):
                HomePage(seconds: model.shown.timeIntervalSinceReferenceDate, model: model, router: router, forecast: forecast)
                    .transition(.opacity)
            case .loading: HomeWaiting(place: model.place, now: model.now).transition(.opacity)
            case .empty:
                HomeMessage(now: model.now, place: nil, weather: .small, scale: 0.56, title: "No places yet", message: "Add one to see its sky.", action: "Add a place") { router.sheet = .search }
                    .transition(.opacity)
            case .failed(let failure):
                HomeMessage(now: model.now, place: model.place, weather: .lost, title: failure.title, message: failure.message, action: "Try again", perform: { Task { await model.load() } },
                            startOver: failure.canStartOver ? { router.sheet = .startOver } : nil)
                    .transition(.opacity)
                    .onAppear { haptics?.refused() }
            }
        }
        .animation(environment.motion(Motion.weather), value: stage)
        .task { await model.load() }
        .task { await model.follow() }
    }

    private var stage: Int {
        switch model.state {
        case .loading: 0
        case .empty: 1
        case .loaded: 2
        case .failed: 3
        }
    }
}

#if DEBUG
#Preview("Damaged file") { PreviewStage(.damaged) }
#Preview("Noon") { PreviewStage() }
#Preview("Golden hour") { PreviewStage(hour: 20.2) }
#Preview("Dusk") { PreviewStage(hour: 21.3, scheme: .light) }
#Preview("Night") { PreviewStage(hour: 1) }
#Preview("Overcast") { PreviewStage(weather: .overcast) }
#Preview("Rain") { PreviewStage(weather: .rain, scheme: .light) }
#Preview("Storm") { PreviewStage(weather: .storm, hour: 18) }
#Preview("Snow") { PreviewStage(weather: .snow) }
#Preview("Fog") { PreviewStage(weather: .fog, hour: 8) }
#endif
