import SwiftUI

/// What colour each point of the glass is.
///
/// The glass is a solid ball lens. A ray entering near its edge is bent far across to the other side, so the
/// sky is seen upside down and whole, small in the middle and stretched thin at the rim. On top of that come
/// the things that tell the eye it's glass: the side facing the light is darker, the side away from it holds
/// a pool of focused light, and the very edge turns into a mirror.
struct GlassOptics {
    let field: AuraField
    let isDark: Bool
    /// Where the glass is on the screen, 0...1 each way.
    let place: MapPoint
    /// Direction towards the light, in radians, y down. Up and to the left unless a finger says otherwise.
    let lightAngle: Double
    let glow: Double
    private let near: SIMD3<Double>
    private let deep: SIMD3<Double>
    private let pale: SIMD3<Double>

    init(field: AuraField, blend: MoodBlend, isDark: Bool, place: MapPoint, lightAngle: Double, glow: Double) {
        // The limb of light along the horizon is too fine to survive the bend, and would only leave a kink.
        self.field = AuraField(top: field.top, bottom: field.bottom, lights: field.lights.filter { $0.hollow == 0 })
        self.isDark = isDark
        self.place = place
        self.lightAngle = lightAngle
        self.glow = glow
        let mood = MoodLight(blend, isDark: isDark)
        near = mood.near.rgb
        // Halfway to the neighbouring hue, because a yellow light darkened by itself turns to olive.
        let between = Tone(lab: (mood.near.lab + mood.beside.lab) / 2)
        deep = between.scaled(light: isDark ? 0.34 : 0.66, chroma: isDark ? 0.9 : 1.35).rgb
        pale = mood.horizon.rgb
    }

    /// The colour of the shadow the glass throws, and of the bright spot in the middle of it.
    var shadow: SIMD3<Double> { isDark ? deep * 0.35 : deep }
    var focus: SIMD3<Double> { mix(pale, SIMD3(repeating: 1), isDark ? 0.1 : 0.45) }

    /// - Parameters:
    ///   - depth: 0 at the centre, 1 at the edge.
    ///   - angle: Direction from the centre, y down.
    func color(depth: Double, angle: Double) -> SIMD3<Double> {
        let dx = cos(angle), dy = sin(angle)
        // How far across the sky this point looks. Climbs steeply at the rim.
        let bend = 0.42 * depth + 0.30 * pow(depth, 3) + 0.40 * pow(depth, 7)
        func sky(_ spread: Double) -> SIMD3<Double> {
            field.color(x: place.x - dx * bend * spread, y: 0.56 - dy * bend * spread * 0.92)
        }
        // Red bends least and blue most, which is what puts a trace of colour along an edge.
        var color = SIMD3(sky(0.95).x, sky(1).y, sky(1.06).z)

        // 1 facing the light, 0 facing away.
        let facing = 0.5 + 0.5 * cos(angle - lightAngle)
        let edge = smoothstep(0.45, 0.98, depth)
        color = mix(color, near, isDark ? 0.16 : 0.12)
        color = mix(color, deep, edge * (0.16 + 0.52 * facing) * (isDark ? 0.75 : 0.62))

        // The light the ball gathers on its far side: a crescent lying against the edge, with a wide soft
        // bloom reaching back towards the middle.
        let away = atan2(sin(angle - lightAngle - .pi), cos(angle - lightAngle - .pi))
        let across = away * away
        let crescent = exp(-across / 0.75 - pow((depth - 0.80) / 0.15, 2))
        let bloom = exp(-across / 1.6 - pow((depth - 0.62) / 0.42, 2)) * smoothstep(0, 0.5, depth)
        color = mix(color, mix(pale, SIMD3(repeating: 1), isDark ? 0.15 : 0.70), (crescent * 0.62 + bloom * 0.38) * glow * (isDark ? 0.78 : 0.90))

        // A little light creeps right round, just inside the edge, and lifts the glass off what's behind it.
        let halo = smoothstep(0.78, 0.97, depth) * (1 - facing * 0.55)
        color = mix(color, pale, halo * (isDark ? 0.30 : 0.26) * glow)

        // Thin-film colour, strongest just inside the rim.
        let film = smoothstep(0.62, 0.93, depth) * (1 - smoothstep(0.95, 1, depth))
        let phase = angle * 0.16 + depth * 1.1
        let hue = SIMD3(cos(2 * .pi * phase), cos(2 * .pi * (phase + 0.33)), cos(2 * .pi * (phase + 0.67)))
        color += hue * film * ((1 - facing * 0.75) * (isDark ? 0.030 : 0.050))

        // Past a certain slant the surface only reflects.
        let mirror = smoothstep(0.95, 1.0, depth)
        let shine = 0.30 + 0.70 * pow(abs(cos(angle - lightAngle)), 1.5)
        color = mix(color, isDark ? mix(pale, SIMD3(repeating: 1), 0.4) : SIMD3(repeating: 1), mirror * shine * (isDark ? 0.42 : 0.70))
        // By day a glass with no light in it is only a little greyer. By night it nearly goes out.
        return color * min(1, isDark ? 0.45 + 0.55 * glow : 0.80 + 0.20 * glow)
    }
}
