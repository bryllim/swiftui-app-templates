import CoreGraphics
import Foundation
import Lapidary
import Observation
import simd

/// Turns one stone, and decides which picture of it to show.
///
/// Every quantity that can change (which way it faces, how much is cut, how brightly it is lit, how far apart its
/// halves are) has a value and a place it is heading for. While anything is still on its way the view calls `tick`
/// once a frame, and the graphics processor draws the stone afresh on a stage. When everything has arrived the ticking
/// stops, one still is made and laid over the stage, the stage is struck, and from then on the stone costs nothing.
///
/// Where there is no Metal, or it is not ready yet, drafts traced on the processor stand in for the stage.
@MainActor
@Observable
final class Turntable {
    private(set) var draft: Darkroom.Draft?
    private(set) var still: Darkroom.Still?
    /// Where a moving stone is drawn. There is one only while it moves.
    private(set) var stage: Stage?
    /// Whether the view needs to keep calling `tick`.
    private(set) var isMoving = false

    /// Which way it has been pushed from its resting posture, as an axis whose length is the angle.
    @ObservationIgnored private var push = SIMD3<Float>.zero
    @ObservationIgnored private var speed = SIMD3<Float>.zero
    @ObservationIgnored private var held: (from: SIMD3<Float>, at: SIMD3<Float>)?
    @ObservationIgnored private var look: StoneLook?
    @ObservationIgnored private var posture = Mood.studying.posture
    /// share, exposure, gap and lamp power, in that order, so that they can be moved together.
    @ObservationIgnored private var level = SIMD4<Float>.zero
    @ObservationIgnored private var lamp = SIMD3<Float>(0, 0, 1)
    @ObservationIgnored private var touchLamp: SIMD3<Float>?
    @ObservationIgnored private var flash: Float = 0
    @ObservationIgnored private var frame = Frame()
    @ObservationIgnored private var last: Date?
    /// Pictures asked for and not finished.
    @ObservationIgnored private var underWay = 0
    @ObservationIgnored private var side = 0
    @ObservationIgnored private var pace = Pace()
    @ObservationIgnored private var making: Task<Void, Never>?

    /// The size and surroundings the pictures are for.
    struct Frame: Equatable {
        var pixels = 0
        var isDark = true
        /// The brightness of the surface the stone lies on, if it is to throw anything on it.
        var ground: Float?
    }

    // MARK: What the view asks for

    /// - Parameter entrance: how far it is turned when it is first seen, before it comes to rest.
    func show(_ look: StoneLook, in frame: Frame, entrance: SIMD3<Float> = .zero, isStill: Bool) {
        guard look != self.look || frame != self.frame else { return }
        let isFirst = self.look == nil, isOther = self.look?.choice != look.choice
        if frame.pixels != self.frame.pixels { (side, stage) = (min(frame.pixels, 420), nil) }
        self.look = look
        self.frame = frame
        if isFirst || isOther || isStill {
            level = goal
            posture = look.mood.posture
            lamp = look.mood.lamp.from
            push = isStill ? .zero : entrance
            speed = .zero
        }
        if !isMoving, simd_length(push) < 0.001, isArrived { settle() } else { start() }
    }

    /// The finger has moved this far, in stone widths, since it came down at `point` (-1 to 1 across the stone).
    func drag(by distance: SIMD2<Float>, at point: SIMD2<Float>) {
        let turn = SIMD3<Float>(distance.y, distance.x, 0) * 2.1
        if held == nil { held = (push, turn) }
        guard let held else { return }
        let next = held.from + turn - held.at
        speed = speed * 0.6 + (next - push) * 60 * 0.4
        push = next
        touchLamp = simd_normalize(SIMD3(point.x * 1.1, -point.y * 1.1, 0.75))
        start()
    }

    func release() {
        held = nil
        touchLamp = nil
        let fastest: Float = 14
        if simd_length(speed) > fastest { speed = simd_normalize(speed) * fastest }
        start()
    }

    /// Gives it a nudge, as each answer does.
    func nudge(_ way: SIMD3<Float>, light: Float) {
        speed += way
        flash = max(flash, light)
        start()
    }

    // MARK: Moving

    private var goal: SIMD4<Float> {
        guard let look else { return .zero }
        return SIMD4(Float(look.share), look.exposure(isDark: frame.isDark), look.mood.gap,
                     touchLamp == nil ? look.lampPower : max(look.lampPower, 1.1))
    }

    private var isArrived: Bool {
        guard let look else { return true }
        return simd_reduce_max(simd_abs(goal - level)) < 0.004 && flash < 0.02 && abs(simd_dot(posture.vector, look.mood.posture.vector)) > 0.999_99
    }

    private func start() {
        making?.cancel()
        guard !isMoving else { return }
        isMoving = true
        last = nil
    }

    func tick(_ now: Date) {
        guard isMoving, let look else { return }
        // A long gap means the app was away. Carry on from here instead of leaping.
        let dt = Float(min(max(last.map { now.timeIntervalSince($0) } ?? 1 / 60, 0), 1 / 20))
        last = now
        if held == nil {
            // A critically damped spring, solved exactly, so it neither overshoots nor depends on the frame rate.
            let stiffness: Float = 4.2, fade = exp(-stiffness * dt), pull = speed + push * stiffness
            push = (push + pull * dt) * fade
            speed = (speed - pull * stiffness * dt) * fade
        } else {
            speed *= exp(-9 * dt)
        }
        let ease = 1 - exp(-6.5 * dt)
        level += (goal - level) * ease
        flash *= exp(-3.4 * dt)
        posture = simd_slerp(posture, look.mood.posture, ease)
        lamp = simd_normalize(lamp + ((touchLamp ?? look.mood.lamp.from) - lamp) * min(1, ease * 1.8) + SIMD3(0, 0, 0.0001))

        if held == nil, isArrived, simd_length(push) < 0.002, simd_length(speed) < 0.02 {
            isMoving = false
            (push, speed, level, flash, posture) = (.zero, .zero, goal, 0, look.mood.posture)
            settle()
        } else {
            take(shot)
        }
    }

    private var shot: Shot {
        let choice = look?.choice ?? StoneChoice(cut: .round, seed: 1), angle = simd_length(push)
        let turned = angle > 0.000_1 ? simd_quatf(angle: angle, axis: push / angle) * posture : posture
        return Shot(stone: choice.stone(share: level.x, gap: level.z), turn: turned, room: frame.isDark ? .black : .white,
                    exposure: level.y * (1 + flash * 0.9), lamp: lamp, lampPower: level.w + flash * 1.6)
    }

    // MARK: Pictures

    /// Asks for one frame. If the last ones are still being made this one is skipped, and the next asks for where the
    /// stone has got to by then, so a slow phone shows fewer positions but never a late one.
    private func take(_ shot: Shot) {
        guard side > 0, let tracer = MetalTracer.ready else { return takeDraft(shot) }
        if stage == nil { stage = Stage(pixels: frame.pixels) }
        guard let stage, underWay < 2 else { return }
        underWay += 1
        tracer.present(shot, on: stage, pace: pace.step, ground: frame.ground) { [weak self] spent in
            Task { @MainActor in self?.arrived(on: stage, spent: spent) }
        }
    }

    private func arrived(on stage: Stage, spent: Double?) {
        underWay -= 1
        guard let spent, stage === self.stage else { return }
        pace.note(spent)
        // The still covers the stage until there is something on it to see.
        // Written only when there is one to take away, because every write has the view worked out again.
        if isMoving, still != nil || draft != nil { (still, draft) = (nil, nil) }
    }

    private func takeDraft(_ shot: Shot) {
        guard underWay == 0, side > 0 else { return }
        underWay = 1
        let ground = frame.ground, side = side
        Task {
            let made = await Darkroom.draft(shot, side: side, ground: ground)
            underWay = 0
            guard isMoving || still == nil else { return }
            draft = made
            still = nil
            self.side = Pace.side(after: made.milliseconds, at: side, most: frame.pixels)
        }
    }

    private func settle() {
        guard let look, frame.pixels > 0 else { return }
        let key = "\(look)|\(frame)", shot = shot, frame = frame
        making?.cancel()
        making = Task {
            var made = StillCache[key]
            if made == nil {
                if stage == nil, MetalTracer.ready == nil {
                    // Something to look at while the processor works on the finished picture.
                    let first = await Darkroom.draft(shot, side: frame.pixels, ground: frame.ground)
                    guard !Task.isCancelled else { return }
                    (draft, still) = (first, nil)
                }
                made = await Darkroom.still(shot, side: frame.pixels, ground: frame.ground)
                StillCache[key] = made
            }
            guard !Task.isCancelled else { return }
            still = made
            // Once they are covered the moving pictures go, or their edges would show round the outside.
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled else { return }
            (draft, stage) = (nil, nil)
        }
    }
}
