import SwiftUI

/// The stone in the middle of the sand and everything a finger can do to it: turn round it to set a
/// length, tap it to pause, hold it to end.
struct StoneControl: View {
    var model: FocusViewModel
    var layout: StageLayout
    var phase: FocusPhase
    var mood: StoneMood
    @Binding var hold: Double
    @Binding var fingerAngle: Double?
    /// Asks for the words that say what the stone does.
    var onAskForHelp: () -> Void

    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @State private var isPressed = false
    @State private var isHolding = false
    @State private var holdTask: Task<Void, Never>?

    /// How far from the stone a finger can be and still turn the dial, in stones.
    private static let reach: CGFloat = 3.4

    private var pebble: Pebble { model.project?.stone ?? .egg }
    private var isRunning: Bool { phase == .working || phase == .paused || phase == .resting }

    var body: some View {
        ZStack {
            StoneView(pebble: pebble, mood: mood, radius: layout.stone)
            if phase == .working, let running = model.running {
                TimelineView(.animation(minimumInterval: 1.0 / 12, paused: environment.accessibilityReduceMotion)) { _ in
                    StoneEdge(pebble: pebble, radius: layout.stone,
                              angle: running.elapsed(at: model.time.now).truncatingRemainder(dividingBy: 60) * 6)
                }
                .transition(.opacity)
            }
        }
        .scaleEffect(isPressed ? 0.975 : 1)
        .animation(environment.motion(Motion.tap), value: isPressed)
        .frame(width: area, height: area)
        .contentShape(.circle)
        .gesture(gesture)
        .position(layout.centre)
        .modifier(StoneAccessibility(model: model, phase: phase))
    }

    private var area: CGFloat { layout.stone * 2 * (phase == .setting ? Self.reach : 1.5) }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged(touch)
            .onEnded { _ in lift() }
    }

    private func touch(_ value: DragGesture.Value) {
        let offset = CGVector(dx: value.location.x - area / 2, dy: value.location.y - area / 2)
        let isOnStone = hypot(value.startLocation.x - area / 2, value.startLocation.y - area / 2) < layout.stone * 1.25
        if phase == .setting {
            isPressed = isOnStone && hypot(value.translation.width, value.translation.height) < 6
            guard !isPressed else { return }
            let angle = (atan2(offset.dx, -offset.dy) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            if fingerAngle == nil { haptics?.press() }
            fingerAngle = angle
            if let minutes = model.turnDial(to: angle) { haptics?.ring(isFifth: minutes % 5 == 0) }
        } else if isRunning, isOnStone, !isPressed {
            press()
        }
    }

    private func press() {
        isPressed = true
        haptics?.press()
        holdTask = Task {
            // A tap is over before this, so tapping never disturbs the sand.
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            isHolding = true
            withAnimation(Motion.hold) { hold = 1 }
            try? await Task.sleep(for: .seconds(Motion.holdDuration))
            guard !Task.isCancelled else { return }
            haptics?.set()
            await model.end()
            isPressed = false
            isHolding = false
            withAnimation(environment.motion(Motion.sweep)) { hold = 0 }
        }
    }

    private func lift() {
        if phase == .setting {
            if isPressed { onAskForHelp() }
            withAnimation(environment.motion(Motion.settle)) {
                model.releaseDial()
                fingerAngle = nil
            }
        } else if isPressed {
            holdTask?.cancel()
            if isHolding {
                withAnimation(environment.motion(Motion.settle)) { hold = 0 }
                onAskForHelp()
            } else {
                Task { await model.togglePause() }
            }
        }
        isPressed = false
        isHolding = false
    }
}

/// The same things without a finger on the glass.
private struct StoneAccessibility: ViewModifier {
    var model: FocusViewModel
    var phase: FocusPhase

    func body(content: Content) -> some View {
        let element = content.accessibilityElement(children: .ignore)
        switch phase {
        case .setting:
            element
                .accessibilityLabel("Length")
                .accessibilityValue(Wording.spokenDuration(model.dial.minutes))
                .accessibilityHint("One ring in the sand for each minute")
                .accessibilityAdjustableAction { direction in
                    model.setMinutes(model.dial.minutes + (direction == .increment ? 5 : -5))
                }
        case .working, .paused, .resting:
            element
                .accessibilityLabel(phase == .resting ? "Break" : model.project?.name ?? "Session")
                .accessibilityValue(spokenRemaining)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(phase == .paused ? "Carries on" : "Pauses")
                .accessibilityAction { Task { await model.togglePause() } }
                .accessibilityAction(named: phase == .resting ? "End the break" : "End early") { Task { await model.end() } }
        case .finished:
            element.accessibilityHidden(true)
        }
    }

    private var spokenRemaining: String {
        let left = model.running?.remaining(at: model.time.now) ?? 0
        return "\(Wording.spokenDuration(Int((left / 60).rounded(.up)))) left\(phase == .paused ? ", paused" : "")"
    }
}
