import SwiftUI

/// The room's one light, falling away into the ground. It is as strong as the month is healthy, and
/// leaves with the page as it scrolls.
struct Horizon: View {
    /// 0 is a dark room, 1 is full light.
    let strength: Double

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pictures: [ColorScheme: CGImage] = Self.made

    nonisolated static let height = HorizonPicture.page.height
    /// Kept for the life of the app. The page is rebuilt on every change of tab.
    private static var made: [ColorScheme: CGImage] = [:]

    var body: some View {
        ZStack {
            if let picture = pictures[scheme] {
                Image(decorative: picture, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .overlay {
                        Grain(strength: 0.03)
                            .mask { LinearGradient(colors: [.white, .clear], startPoint: .top, endPoint: .bottom) }
                    }
                    .opacity(strength)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .accessibilityHidden(true)
        .task(id: scheme) { await light() }
    }

    /// The page never waits for its light: the words and figures are up first and the light follows.
    private func light() async {
        guard pictures[scheme] == nil else { return }
        let isDark = scheme == .dark
        let picture = await Task.detached(priority: .userInitiated) {
            _ = GrainTile.image
            return HorizonPicture.make(isDark: isDark)
        }.value
        Self.made[scheme] = picture
        withAnimation(Motion.light.animation(reduced: reduceMotion)) { pictures[scheme] = picture }
    }
}

extension MonthPace {
    var horizon: Double {
        switch self {
        case .ahead: 1
        case .behind: 0.8
        case .low: 0.58
        case .over: 0.34
        }
    }

    var mood: PearlMood {
        switch self {
        case .ahead: .bright
        case .behind: .even
        case .low: .low
        case .over: .over
        }
    }
}

#Preview("Horizon") {
    VStack(spacing: 0) {
        Horizon(strength: 1)
        Horizon(strength: 1).environment(\.colorScheme, .light).background(.white)
    }
    .background(.black)
    .environment(\.colorScheme, .dark)
}
