import Gimbal
import SwiftUI

extension Finish {
    init(_ palette: Palette) { self = palette.isDark ? .graphite : .bare }
}

/// The instrument, alive. Drag sideways to take hold of it, then any way; let go and it runs on, then comes back.
struct GyroView: View {
    var state: GyroState
    /// The width of the largest ring.
    var diameter: CGFloat
    var hasEntrance = false
    /// What VoiceOver says it is showing.
    var label: String

    @State private var stage = GyroStage()
    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.haptics) private var haptics
    @State private var isHeld = false
    @State private var clock = FrameClock()

    var body: some View {
        let setting = GyroStage.Setting(state: state, finish: Finish(palette), diameter: diameter, scale: scale, reducesMotion: reducesMotion)
        let side = GyroStillRequest.side(for: diameter)
        GyroPicture(picture: stage.picture, side: side)
        // The shadow may spill out. The space it takes is the rings' own.
        .frame(width: diameter, height: diameter)
        .contentShape(.circle)
        .onTapGesture { place in
            haptics?.tick()
            stage.tap(at: CGSize(width: place.x - diameter / 2, height: place.y - diameter / 2))
        }
        .onSidewaysDrag { drag in
            if !isHeld { haptics?.hold() }
            isHeld = true
            stage.drag(to: drag.location)
        } ended: { _ in
            isHeld = false
            stage.release()
        }
        .onChange(of: setting, initial: true) { _, new in stage.show(new, entrance: hasEntrance) }
        .onChange(of: stage.isMoving) { run() }
        .onAppear(perform: run)
        .onDisappear { clock.stop() }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAction(named: "Turn") { stage.tap(at: CGSize(width: diameter / 2, height: 0)) }
    }

    /// The clock runs only while the instrument moves and can be seen.
    private func run() {
        if stage.isMoving { clock.run { _ in stage.tick(.now) } } else { clock.stop() }
    }
}

/// Only this is redrawn while the instrument turns.
private struct GyroPicture: View {
    var picture: CGImage?
    var side: CGFloat

    var body: some View {
        ZStack {
            if let picture {
                Image(decorative: picture, scale: 1).resizable().interpolation(.medium)
                    // Only seen when motion is reduced: nothing else changes the picture inside an animation.
                    .contentTransition(.opacity)
                    .frame(width: side, height: side)
            }
        }
        .frame(width: side, height: side)
        .allowsHitTesting(false)
    }
}

/// The instrument at rest, as a picture. For anywhere it is small or only there to be seen.
struct GyroMark: View {
    var state: GyroState
    var diameter: CGFloat

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale
    /// Bumped when the picture is ready, because the shelf is not observed.
    @State private var prints = 0

    init(_ mood: Mood, diameter: CGFloat) { self.init(state: GyroState(mood: mood), diameter: diameter) }

    init(state: GyroState, diameter: CGFloat) { (self.state, self.diameter) = (state, diameter) }

    var body: some View {
        let request = GyroStillRequest(state: state, finish: Finish(palette), diameter: diameter, scale: scale)
        GyroPicture(picture: prints >= 0 ? GyroPress.kept(request) : nil, side: GyroStillRequest.side(for: diameter))
            .frame(width: diameter, height: diameter)
            .task(id: request) {
                guard GyroPress.kept(request) == nil else { return }
                _ = await GyroPress.still(request)
                prints += 1
            }
            .accessibilityHidden(true)
    }
}

#Preview("Moods") {
    ScrollView {
        LazyVGrid(columns: [GridItem(), GridItem()], spacing: 40) {
            ForEach(Mood.allCases, id: \.self) { mood in
                VStack(spacing: 16) {
                    GyroMark(mood, diameter: 150)
                    HStack(spacing: 10) {
                        GyroMark(mood, diameter: 28)
                        Text(mood.rawValue.capitalized).textStyle(.body)
                    }
                }
            }
        }
        .padding()
    }
    .foregroundStyle(Palette.dark.text.color)
    .background(Palette.dark.ground.color)
}
