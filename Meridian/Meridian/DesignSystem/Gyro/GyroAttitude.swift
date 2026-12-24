import Foundation
import Gimbal
import simd

/// How the instrument stands when it is at rest in a mood: the tilt of its frame, the angle of each gimbal,
/// where the globe is turned, and how much light there is.
struct GyroAttitude: Equatable, Sendable {
    var frame: simd_quatf
    var angles: SIMD3<Float>
    var globe: simd_quatf
    var light: Float = 1
    var glow: Float = 1

    /// Gimbal angles with nothing done. Each share of readiness brings one of them back towards nought.
    static let open = SIMD3<Float>(0.9, 0.9, -0.9)
    private static let openFrame = turn(-38, 30, -14)
    /// Leaning away, as a planet's rings do, so that the lamp runs along every edge at once.
    private static let alignedFrame = turn(0, 0, -17) * turn(-60, 0, -20)

    /// Nearly face on, so that the ring is a frame for the globe.
    private static let closeFrame = turn(-24, 16, -8)

    init(_ state: GyroState) {
        globe = Self.globe(facing: state.here ?? Self.middle(of: state.legs))
        let shares = SIMD3<Float>(Float(state.booked), Float(state.papers), Float(state.packed))
        switch state.mood {
        case .idle:
            (frame, angles) = (Self.turn(-18, 22, -10), [1.0, -0.8, 0.9])
        case .planning:
            // The frame leans over only as the last things are done, so the final step is the one that is seen.
            let ready = (shares.x + shares.y + shares.z) / 3
            frame = simd_slerp(Self.openFrame, Self.alignedFrame, ready * ready * 0.45)
            // Never quite in line until it is: a ring has to be seen to be out.
            angles = Self.open * (SIMD3(repeating: 1.12) - shares)
            for index in 0..<3 where shares[index] >= 1 { angles[index] = 0 }
        case .aligned:
            (frame, angles) = (Self.alignedFrame, .zero)
        case .travelling:
            (frame, angles) = (Self.precessing(0.9), .zero)
        case .home:
            (frame, angles, light, glow) = (Self.turn(-7, 6, 0), .zero, 0.62, 0.35)
        case .lost:
            (frame, angles, light, glow) = (Self.turn(24, 38, 30), [1.45, -1.15, 1.7], 0.26, 0)
        }
        if state.here != nil { (frame, angles) = (Self.closeFrame, .zero) }
        if state.isWaiting { (light, glow) = (Self.waitingLight, 0) }
    }

    /// Hardly any light, for as long as there is nothing to show.
    private static let waitingLight: Float = 0.2

    func pose(turned: simd_quatf = simd_quatf(angle: 0, axis: [0, 0, 1])) -> Pose {
        Pose(frame: turned * frame, angles: [angles.x, angles.y, angles.z], globe: turned * globe, light: light)
    }

    /// The plane of the rings part way through a slow circle, as a top's is when it leans.
    static func precessing(_ phase: Float) -> simd_quatf {
        let around = simd_quatf(angle: phase, axis: [0, 0, 1])
        return turn(-22, 0, 0) * around * simd_quatf(angle: -0.72, axis: [1, 0, 0]) * around.inverse
    }

    /// Degrees about x, then y, then z of the camera.
    static func turn(_ x: Float, _ y: Float, _ z: Float) -> simd_quatf {
        let degree = Float.pi / 180
        return simd_quatf(angle: x * degree, axis: [1, 0, 0]) * simd_quatf(angle: y * degree, axis: [0, 1, 0]) * simd_quatf(angle: z * degree, axis: [0, 0, 1])
    }

    /// Turns a place on the Earth to the front, a little above the middle, with north near the top.
    static func globe(facing point: GeoPoint) -> simd_quatf {
        let degree = Float.pi / 180
        // The Earth's x, y and z as the camera's: towards the viewer, to the right, and up.
        let upright = simd_quatf(simd_float3x3([0, 0, 1], [1, 0, 0], [0, 1, 0]))
        let latitude = Float(min(max(point.latitude, -50), 50)) - 14
        return simd_quatf(angle: -12 * degree, axis: [0, 0, 1]) * simd_quatf(angle: latitude * degree, axis: [1, 0, 0])
            * simd_quatf(angle: -Float(point.longitude) * degree, axis: [0, 1, 0]) * upright
    }

    /// The middle of the next leg, or of the longest.
    private static func middle(of legs: [GyroState.Leg]) -> GeoPoint {
        let longest = legs.max { GreatCircle(from: $0.from, to: $0.to).angle < GreatCircle(from: $1.from, to: $1.to).angle }
        guard let leg = legs.first(where: \.isNext) ?? longest else { return GeoPoint(latitude: 30, longitude: 10) }
        return GreatCircle(from: leg.from, to: leg.to).point(at: 0.5)
    }
}
