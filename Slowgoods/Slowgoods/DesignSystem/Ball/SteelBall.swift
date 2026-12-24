import SwiftUI

/// What the ball is doing. It has no face: light, finish and where it comes to rest do the talking.
enum BallMood: String, CaseIterable, Sendable {
    /// Still, with the key light on its shoulder.
    case resting
    /// The lamps go slowly round it while something loads.
    case waiting
    /// Rolls in from the side and stops. There is nothing else here.
    case empty
    /// Off centre and clouded over. Something went wrong.
    case dulled
    /// The light on it comes apart into colours. Something went right.
    case split
}

/// The shop's mark: a polished steel ball with a studio reflected in it. Drag across it and the light follows.
struct SteelBall: View {
    let mood: BallMood
    var size = 160.0
    /// Small ones sit in a line of text and stay still.
    var isLively = true

    @State private var roll = 0.0
    @State private var held: Double?
    @State private var isParted = false
    @Environment(\.motion) private var motion

    var body: some View {
        Rolling(progress: roll) { roll in
            face.offset(x: offset(roll))
        }
        .frame(width: size, height: size)
        .contentShape(.circle)
        .onSidewaysDrag { drag in
            guard isLively else { return }
            held = Double(drag.location.x / size - 0.5) * 2.6
        } ended: { _ in
            withAnimation(motion(Motion.settle)) { held = nil }
        }
        .onAppear {
            guard isLively, !motion.isReduced else { return arrive() }
            withAnimation(Motion.roll) { roll = 1 }
            withAnimation(Motion.settle.delay(0.35)) { isParted = true }
        }
        .accessibilityHidden(true)
    }

    private func arrive() { (roll, isParted) = (1, true) }

    @ViewBuilder private var face: some View {
        if mood == .waiting, !motion.isReduced {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                let step = Int(timeline.date.timeIntervalSinceReferenceDate * 20) % OrbitingLight.steps
                OrbitingLight(size: size, step: step)
            }
        } else if let held {
            // Whole steps, so the same few pictures come round again.
            ObjectView(subject, light: (held * 14).rounded() / 14)
        } else {
            ZStack {
                ObjectView(subject, light: restingLight)
                    // Gone once it is covered, or its shadow would count twice.
                    .opacity(mood == .split && isParted ? 0 : 1)
                    .animation(.linear(duration: 0.1).delay(0.9), value: isParted)
                if mood == .split { ObjectView(subject, light: restingLight, split: 0.2).opacity(isParted ? 1 : 0) }
            }
        }
    }

    private var subject: Subject { .steelBall(isDull: mood == .dulled) }

    private var restingLight: Double {
        switch mood {
        case .resting, .split, .waiting: 0
        case .empty: 0.55
        case .dulled: -0.5
        }
    }

    /// Where along the floor it is. Only an empty page sends it rolling; trouble leaves it to one side.
    private func offset(_ roll: Double) -> Double {
        switch mood {
        case .empty: isLively ? -(size * 2.4) * (1 - roll) : 0
        case .dulled: isLively ? size * 0.34 * roll : size * 0.12
        default: 0
        }
    }
}

/// Hands its content each step of an animated value.
private struct Rolling<Content: View>: View, Animatable {
    var progress: Double
    @ViewBuilder let content: (Double) -> Content

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View { content(progress) }
}

/// The lamps carried round the ball. Every step is taken once and then kept.
private struct OrbitingLight: View {
    static let steps = 48
    let size: Double
    let step: Int
    @State private var turned: [Int: Photograph] = [:]
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale

    var body: some View {
        ZStack {
            // Until the round is complete, hold the nearest step already taken.
            if let photograph = turned[step] ?? turned[turned.keys.filter { $0 < step }.max() ?? 0] { PhotographView(photograph: photograph) }
        }
        .frame(width: size, height: size)
        .task(id: scheme) {
            for step in 0..<Self.steps {
                let light = 2 * Double.pi * Double(step) / Double(Self.steps)
                // It moves, so it need not be as sharp as a picture that stands still.
                let request = PhotoRequest(.steelBall(isDull: false), studio: .init(scheme), yaw: 0, light: light, size: CGSize(width: size, height: size), scale: min(scale, 2))
                guard let photograph = await Darkroom.table.develop(request) else { return }
                turned[step] = photograph
            }
        }
    }
}

#Preview("Every state") {
    ScrollView {
        VStack(spacing: 60) {
            ForEach(BallMood.allCases, id: \.self) { mood in
                HStack(spacing: 60) {
                    SteelBall(mood: mood, size: 28, isLively: false)
                    SteelBall(mood: mood, size: 160)
                }
            }
        }
        .padding(60)
    }
    .background(.ground)
}
