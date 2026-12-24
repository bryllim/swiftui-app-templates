import Gimbal
import Observation
import SwiftUI

/// Keeps one instrument moving: steps its springs, asks for a picture, shows it, and stops when it stops.
///
/// Pictures taken while it turns are as sharp as this phone can manage in half a frame, and the last one is
/// always full size. At rest nothing runs at all.
@MainActor
@Observable
final class GyroStage {
    struct Setting: Equatable {
        var state: GyroState
        var finish: Finish
        var diameter: Double
        var scale: Double
        var reducesMotion: Bool
    }

    private(set) var picture: CGImage?
    /// True while pictures are being taken. The view's clock runs only then.
    private(set) var isMoving = false
    /// Milliseconds the last few pictures took, newest last.
    @ObservationIgnored private(set) var costs: [Double] = []

    @ObservationIgnored private var motion: GyroMotion?
    @ObservationIgnored private var setting: Setting?
    @ObservationIgnored private var lastTick: Date?
    @ObservationIgnored private var isBusy = false
    @ObservationIgnored private var grip: (from: CGPoint, turn: SIMD3<Float>)?
    /// Pixels per point while moving. Finds its own level.
    @ObservationIgnored private var draft = 2.0

    /// - Parameter entrance: Swings in from scattered the first time.
    func show(_ next: Setting, entrance: Bool) {
        guard next.diameter > 1, next != setting else { return }
        let attitude = GyroAttitude(next.state), isFirst = motion == nil, moodChanged = setting?.state.mood != next.state.mood
        setting = next
        var moving = motion ?? GyroMotion(attitude)
        moving.aim(at: attitude)
        if next.reducesMotion {
            moving.jump()
        } else {
            if isFirst, entrance { moving.scatter() }
            if next.state.cruises, isFirst || moodChanged { moving.cruise() }
        }
        motion = moving
        start()
    }

    func drag(to place: CGPoint) {
        guard var moving = motion, let setting else { return }
        if grip == nil { grip = (place, moving.turn) }
        guard let grip else { return }
        // The rings turn as if the finger were on a ball as wide as the largest of them.
        let radius = Float(setting.diameter / 2)
        moving.hold(grip.turn + SIMD3(Float(place.y - grip.from.y), Float(place.x - grip.from.x), 0) / radius)
        motion = moving
        start()
    }

    func release() {
        grip = nil
        guard var moving = motion else { return }
        moving.release()
        if setting?.reducesMotion == true { moving.jump() }
        if setting?.state.cruises == true, setting?.reducesMotion == false { moving.cruise() }
        motion = moving
        start()
    }

    /// Answers a tap at a place measured from the middle.
    func tap(at offset: CGSize) {
        guard var moving = motion, let setting, !setting.reducesMotion else { return }
        let radius = Float(setting.diameter / 2)
        moving.nudge(SIMD3(Float(offset.height) / radius, Float(offset.width) / radius + 0.4, 0) * 3.2)
        motion = moving
        start()
    }

    private func start() {
        if !isMoving { lastTick = nil }
        isMoving = true
        // The first picture should not wait for the clock to start.
        if picture == nil { tick(.now) }
    }

    func tick(_ now: Date) {
        guard isMoving, !isBusy, var moving = motion, let setting else { return }
        let seconds = lastTick.map { now.timeIntervalSince($0) } ?? 0
        lastTick = now
        let goesOn = moving.step(Float(min(max(seconds, 0), 0.1)))
        motion = moving
        let scale = goesOn ? min(draft, setting.scale) : setting.scale
        let side = Int((GyroStillRequest.side(for: setting.diameter) * scale).rounded())
        let instrument = GyroDesign.instrument(setting.state, finish: setting.finish, size: .init(points: setting.diameter), glow: moving.lit)
        let pose = moving.pose, shot = Shot(side: side, fit: Float(GyroStillRequest.fit), looks: goesOn ? 4 : 12)
        isBusy = true
        Task {
            let print = await GyroPress.take(instrument, pose, shot)
            isBusy = false
            if let print {
                let settles = !goesOn && setting.reducesMotion
                withAnimation(settles ? Motion.still : nil) { picture = print.image }
                if goesOn { pace(print.seconds) }
            }
            // Something may have been asked for while this one was being taken.
            if !goesOn, motion == moving, self.setting == setting { isMoving = false }
        }
    }

    /// Sharper when there is time to spare and coarser when there is not. The aim is well under one frame at 60 a second.
    private func pace(_ seconds: Double) {
        costs = costs.suffix(119) + [seconds * 1_000]
        if seconds > 0.0115 { draft = max(draft * 0.88, 1.2) }
        if seconds < 0.006 { draft = min(draft * 1.05, setting?.scale ?? 3) }
    }
}
