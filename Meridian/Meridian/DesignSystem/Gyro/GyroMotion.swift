import Foundation
import Gimbal
import simd

/// The instrument in motion. Everything is a damped spring, stepped by the time that really passed, so a
/// turn can be caught, thrown or changed half way without a jump.
struct GyroMotion: Equatable, Sendable {
    private(set) var target: GyroAttitude
    /// Where the gimbals and frame are now.
    private var angles: SIMD3<Float>
    private var angleSpeed = SIMD3<Float>.zero
    private var frame: simd_quatf
    private var frameSpeed = SIMD3<Float>.zero
    private var globe: simd_quatf
    private var light: Float
    private var glow: Float
    /// How far a hand has turned the whole thing, as an axis with its angle for a length.
    private(set) var turn = SIMD3<Float>.zero
    private var turnSpeed = SIMD3<Float>.zero
    private var held: SIMD3<Float>?
    private var sinceRelease: Float = 10
    /// Seconds of slow turning left, and how far round it is.
    private(set) var coasting: Float = 0
    private var phase: Float = 0.9

    /// Seconds a travelling instrument keeps turning after it appears or is touched. Then it rests, and costs nothing.
    static let cruise: Float = 14

    init(_ target: GyroAttitude) {
        self.target = target
        (angles, frame, globe, light, glow) = (target.angles, target.frame, target.globe, target.light, target.glow)
    }

    var pose: Pose {
        let angle = simd_length(turn)
        let turned = angle > 1e-5 ? simd_quatf(angle: angle, axis: turn / angle) : simd_quatf(angle: 0, axis: [0, 0, 1])
        return Pose(frame: turned * frame, angles: [angles.x, angles.y, angles.z], globe: turned * globe, light: light)
    }

    var lit: Double { Double(glow) }

    mutating func aim(at next: GyroAttitude) { target = next }

    /// Puts it straight where it is going, for when motion is reduced.
    mutating func jump() {
        let phase = phase
        self = GyroMotion(target)
        self.phase = phase
    }

    /// Starts from the opposite of rest, to swing in when a screen first opens.
    mutating func scatter() {
        angles += SIMD3(0.7, -0.6, 0.8)
        frame = simd_quatf(angle: 0.5, axis: simd_normalize(SIMD3(0.4, 1, 0.2))) * frame
        light *= 0.2
        glow = 0
    }

    mutating func cruise(for seconds: Float = Self.cruise) { coasting = seconds }

    mutating func hold(_ turn: SIMD3<Float>) {
        held = turn
        sinceRelease = 0
    }

    /// Lets go. It keeps the speed the finger gave it.
    mutating func release() {
        guard held != nil else { return }
        held = nil
        sinceRelease = 0
        let most: Float = 9, length = simd_length(turnSpeed)
        if length > most { turnSpeed *= most / length }
    }

    /// A push from a tap.
    mutating func nudge(_ push: SIMD3<Float>) {
        turnSpeed += push
        sinceRelease = 0
    }

    /// Moves everything on. Returns false once it has come to rest.
    mutating func step(_ seconds: Float) -> Bool {
        // Long gaps are taken in short steps, so a dropped frame cannot throw a spring.
        let count = max(Int((seconds / 0.006).rounded(.up)), 1), dt = min(seconds, 0.1) / Float(count)
        for _ in 0..<count { advance(dt) }
        guard held == nil, coasting <= 0 else { return true }
        let error = simd_length(turn) + simd_length(target.angles - angles) + simd_length(Self.difference(target.frame, frame)) + abs(target.light - light) + abs(target.glow - glow)
        let speed = simd_length(turnSpeed) + simd_length(angleSpeed) + simd_length(frameSpeed)
        guard error < 0.003, speed < 0.02 else { return true }
        let wasPhase = phase, resting = target
        self = GyroMotion(resting)
        phase = wasPhase
        return false
    }

    private mutating func advance(_ dt: Float) {
        let before = turnSpeed
        if let held {
            // Follows the finger closely, but through a spring, so its speed is known when it is let go.
            turnSpeed += ((held - turn) * 900 - turnSpeed * 58) * dt
        } else {
            sinceRelease += dt
            // It runs on freely first. The pull back to rest comes in slowly.
            let pull = 11 * Self.ease((sinceRelease - 0.1) / 1.1)
            turnSpeed += (-turn * pull - turnSpeed * (1.1 + 1.75 * pull.squareRoot())) * dt
        }
        turn += turnSpeed * dt

        // Each inner ring would rather stay as it was, so a sudden turn leaves it behind for a moment.
        let push = turnSpeed - before
        let axes = simd_float3x3(frame)
        let lag = SIMD3(simd_dot(push, axes.columns.0), simd_dot(push, axes.columns.1), simd_dot(push, axes.columns.0)) * SIMD3(0.16, 0.2, 0.24)
        angleSpeed += ((target.angles - angles) * SIMD3(30, 26, 22) - angleSpeed * SIMD3(9.4, 8.8, 8.2)) * dt - lag
        angles += angleSpeed * dt

        if coasting > 0 {
            coasting = max(coasting - dt, 0)
            // Slows over the last few seconds instead of stopping.
            phase += dt * 0.42 * Self.ease(coasting / 4)
            target.frame = GyroAttitude.precessing(phase)
        }
        let error = Self.difference(target.frame, frame)
        frameSpeed += (error * 24 - frameSpeed * 9) * dt
        let step = simd_length(frameSpeed) * dt
        if step > 1e-7 { frame = (simd_quatf(angle: step, axis: simd_normalize(frameSpeed)) * frame).normalized }
        let follow = 1 - exp(-dt * 5)
        globe = simd_slerp(globe, target.globe, follow)
        light += (target.light - light) * follow
        glow += (target.glow - glow) * follow
    }

    private static func ease(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// The turn that takes `b` to `a`, by the short way.
    private static func difference(_ a: simd_quatf, _ b: simd_quatf) -> SIMD3<Float> {
        var way = a * b.inverse
        if way.real < 0 { way = simd_quatf(vector: -way.vector) }
        let length = simd_length(way.imag)
        guard length > 1e-6 else { return .zero }
        return way.imag / length * (2 * atan2(length, way.real))
    }
}
