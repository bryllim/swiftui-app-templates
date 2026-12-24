import Foundation
import simd

/// The light of one moment, worked out once and then shared by the sky, the cloud and the fog, so all of them
/// agree about the colour of the evening.
struct Daylight: Sendable {
    let moment: SkyMoment
    let sunView: SIMD3<Float>
    let moonView: SIMD3<Float>
    /// Direct light where the clouds are, a couple of kilometres up, where the sun sets later than on the ground.
    let sun: SIMD3<Float>
    let moon: SIMD3<Float>
    /// Soft light from the sky overhead and from the sea below.
    let above: SIMD3<Float>
    let below: SIMD3<Float>
    /// The colour of a closed sky.
    let grey: SIMD3<Float>
    /// Street light thrown up from the land at night. A closed sky catches it, which is why rainy nights are never black.
    let town: SIMD3<Float>
    /// Pale light from a thin place in a closed sky, low on the right and behind the cloud.
    let rim: SIMD3<Float>
    static let gap = Lamp(across: 0.72, height: 9)
    /// What the shutter does with all this.
    let exposure: Float

    /// The air glows faintly by itself, so even a moonless sky is not black.
    static let night = SIMD3<Float>(0.40, 0.62, 1.50) * 5.0e-6
    private static let moonPower: Float = 7.0e-5

    init(_ moment: SkyMoment) {
        self.moment = moment
        let air = Atmosphere.shared
        let rad = Float.pi / 180
        // Eyes adapt as twilight fades, so to them it goes slowly. Following the sun down at its true pace instead makes
        // half the sky's change happen in one quarter of an hour.
        let slow = moment.sun.height > -4 ? moment.sun.height : -4 - (-4 - moment.sun.height) * 0.56
        sunView = Outlook.direction(across: moment.sun.across, height: slow)
        moonView = Outlook.direction(across: moment.moon.across, height: moment.moon.height)
        let shade = 1 - max(moment.gloom, 0) * 0.86
        moonStrength = Self.moonPower * pow(moment.moonlit, 1.3) * Noise.smooth(-3, 8, moment.moon.height)
        // Cloud hangs high enough to see the sun for a while after it has set below, and through ever more air:
        // that is the slow run from gold to pink to red.
        let seen = moment.sun.height > 3 ? moment.sun.height : 3 - (3 - moment.sun.height) * 0.46
        let low = 1 + 0.6 * Noise.smooth(20, 5, moment.sun.height) * Noise.smooth(-6, 1, moment.sun.height)
        let direct = air.sunlight(sin(seen * rad), at: 2) * low
        // The last light reaches the cloud through so much air that dust greys it: dull rose, never neon.
        let spent = Noise.smooth(2, -6, moment.sun.height)
        let rose = SIMD3<Float>(1.42, 0.90, 0.88) * Tone.luminance(direct) * (1 - 0.35 * spent)
        sun = simd_mix(direct, rose, SIMD3(repeating: 0.72 * spent)) * shade * pow(1 - moment.cover, 1.6)
        moon = air.sunlight(sin(moment.moon.height * rad), at: 3.2) * SIMD3(0.80, 0.92, 1.12) * moonStrength * shade * pow(1 - moment.cover, 1.6)

        var over = SIMD3<Float>.zero, down = SIMD3<Float>.zero
        for a in [-0.9, 0.0, 0.9] as [Float] {
            over += air.sky(Outlook.direction(across: a, height: 48), sun: sunView, haze: moment.haze) / 3
            down += air.sky(Outlook.direction(across: a, height: 7), sun: sunView, haze: moment.haze) / 3
        }
        let mooned = air.sky(Outlook.direction(across: 0.4, height: 48), sun: moonView, haze: 1) * moonStrength
        over += Self.night + mooned
        down += Self.night + mooned
        // A closed sky passes on part of everything that falls on it, with most of the colour stirred out.
        let fallen = air.sunlight(sin(moment.sun.height * rad), at: 3.2) * max(sin(moment.sun.height * rad), 0.02) * 0.105
            + over * 0.62 + down * 0.25 + air.sunlight(sin(moment.moon.height * rad), at: 3) * moonStrength * 0.05
        let flat = Tone.luminance(fallen)
        grey = (SIMD3(0.93, 0.995, 1.10) * flat * 0.72 + fallen * 0.28) * (1 - max(moment.gloom, 0) * 0.62)

        let closed = moment.cover
        // Under a closed sky the light comes from straight above, and the thicker the weather the less gets back up from below.
        let heavy = max(moment.gloom, 0)
        above = simd_mix(over, grey * (1.55 + 0.95 * heavy), SIMD3(repeating: closed))
        below = simd_mix(down * 0.36 + sun * 0.018, grey * (0.40 - 0.36 * heavy), SIMD3(repeating: closed))

        // Exposed as a photographer would: the picture gets darker towards night, but by far less than the light does.
        // Metered as an average of stops, not of light, or the first glow on the horizon would darken everything else at once.
        let open = exp(log(Tone.luminance(over)) * 0.74 + log(Tone.luminance(down)) * 0.26)
        let scene = Noise.mix(open, Tone.luminance(grey), t: closed)
        let aim = Self.aim(moment.sun.height) * (1 + 0.55 * Noise.smooth(0, 1, moment.moonlit) * Noise.smooth(-4, 25, moment.moon.height) * Noise.smooth(-6, -14, moment.sun.height))
        let dark = Noise.smooth(-3, -11, moment.sun.height)
        // By day thick weather darkens the picture. At night the towns below keep it from going black.
        exposure = aim * (moment.gloom > 0 ? 1 - moment.gloom * (0.60 - 0.52 * dark) : 1 - moment.gloom * 1.15) * (1 + 1.1 * dark * closed) / scene
        town = SIMD3(1.0, 0.76, 0.55) * scene * dark * (0.5 + 1.9 * closed)
        // Somewhere the layer is thinner, and what comes through there edges the cloud on that side.
        rim = SIMD3(0.92, 0.98, 1.08) * scene * closed * (0.55 + 1.5 * heavy) * (1 - 0.45 * dark)
    }

    let moonStrength: Float

    /// How bright the middle of the picture should be for each height of the sun.
    private static func aim(_ height: Float) -> Float {
        let stops: [(Float, Float)] = [(-18, 0.013), (-14, 0.017), (-11, 0.025), (-8, 0.040), (-5, 0.063), (-2, 0.092), (1, 0.122), (5, 0.152), (10, 0.170), (18, 0.177), (35, 0.174), (90, 0.170)]
        guard let next = stops.firstIndex(where: { height < $0.0 }) else { return stops[stops.count - 1].1 }
        guard next > 0 else { return stops[0].1 }
        let a = stops[next - 1], b = stops[next]
        return Noise.mix(a.1, b.1, t: (height - a.0) / (b.0 - a.0))
    }
}
