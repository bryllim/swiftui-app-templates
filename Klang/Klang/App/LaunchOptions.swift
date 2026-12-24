#if DEBUG
import SwiftUI

/// Debug launch arguments, so any screen can be opened in any state without tapping. See the README.
///
///     -screen start|live|rest|record|complete|done|log|detail|progress|routine|settings|order|finish|mass
///     -state populated|empty|loading|error
///     -appearance light|dark    -unit kg|lb    -rest <seconds left>
///     -canvas 375x740
@MainActor
struct LaunchOptions {
    static let current = LaunchOptions(UserDefaults.standard)

    private let screen: String?
    private let state: DemoState?
    private let appearance: String?
    private let unit: String?
    private let rest: Double?
    /// Squeezes the app into a smaller phone, for checking layouts without another simulator.
    private let canvas: CGSize?

    private init(_ defaults: UserDefaults) {
        screen = defaults.string(forKey: "screen")
        state = defaults.string(forKey: "state").flatMap(DemoState.init)
        appearance = defaults.string(forKey: "appearance")
        unit = defaults.string(forKey: "unit")
        rest = defaults.string(forKey: "rest").flatMap(Double.init)
        let sides = (defaults.string(forKey: "canvas") ?? "").split(separator: "x").compactMap { Double($0) }
        canvas = sides.count == 2 ? CGSize(width: sides[0], height: sides[1]) : nil
    }

    /// With no `-screen` or `-state` this is the real app on the real file.
    func makeModel() -> AppModel {
        guard screen != nil || state != nil || unit != nil else { return AppModel(context: .live) }
        let isLive = ["live", "rest", "record", "complete", "order", "finish"].contains(screen)
        let active = isLive ? activeSession() : nil
        let context = AppContext.demo(state ?? .populated, unit: unit == "lb" ? .pounds : .kilograms, active: active)
        let model = AppModel(context: context)
        Task { await open(in: model) }
        return model
    }

    private func activeSession() -> ActiveSession {
        let isRest = screen == "rest" || screen == "record"
        var active = ActiveSession.demo(rest: isRest ? rest ?? 107 : nil, record: screen == "record")
        if screen == "complete" {
            for index in active.session.exercises.indices { active.session.exercises[index].targetSets = active.session.exercises[index].sets.count }
        }
        return active
    }

    private func open(in model: AppModel) async {
        switch screen {
        case "live", "rest", "complete": model.openLive()
        case "record":
            // Logged for real, so the record is found the same way it would be in the gym.
            model.openLive()
            while model.live?.state.isLoading == true { try? await Task.sleep(for: .milliseconds(20)) }
            model.live?.undoLastSet()
            model.live?.logSet()
        case "order", "finish":
            model.openLive()
            model.sheet = screen == "order" ? .runningOrder : .finishEarly
        case "log": model.tab = .log
        case "progress": model.tab = .progress
        case "routine":
            let id = try? await firstAnswer { try await model.context.repository.routines().first?.id }
            model.sheet = .routine(id ?? nil)
        case "settings": model.sheet = .settings
        case "detail", "done":
            let id = try? await firstAnswer { try await model.context.repository.sessions().first?.id }
            if screen == "done" { model.showFinished(id ?? UUID()) } else { model.sheet = .session(id ?? UUID()) }
        default: break
        }
    }

    /// The stalled store never answers, and its loading state still has to be reachable.
    private func firstAnswer<T: Sendable>(_ ask: @escaping @Sendable () async throws -> T?) async throws -> T? {
        guard state == nil || state == .populated else { return nil }
        return try await ask()
    }

    @ViewBuilder
    func wrap(_ root: RootView) -> some View {
        Group {
            if screen == "mass" { MassGallery() } else { root }
        }
        .frame(width: canvas?.width, height: canvas?.height)
        .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
    }
}
#endif
