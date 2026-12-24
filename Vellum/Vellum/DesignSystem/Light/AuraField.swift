import Foundation

/// The aura as plain arithmetic: a ground with soft lights laid over it, in a space where the field is one
/// unit wide and one unit tall.
///
/// It is written as a function of position because two things need it. `AuraScene` paints it, and the glass
/// asks it what colour lies in any direction, which is how the glass can bend light it has never seen.
struct AuraField: Equatable, Sendable {
    struct Light: Equatable, Sendable {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
        var color: SIMD3<Double>
        var strength: Double
        /// 0 is brightest in the middle. Above that, the brightest part is a ring at this share of the radius,
        /// soft on its outer side and quick to end on its inner side, like air seen past the edge of a planet.
        var hollow = 0.0
        /// How far it wanders each way from where it stands, and how many seconds it takes to cross over.
        var drift = CGSize.zero
        var period = 60.0

        /// How much of this light is left at `distance`, where 1 is the edge. A bell curve brought exactly
        /// to nothing at the edge, so no light ever has an outline.
        func fade(_ distance: Double) -> Double {
            guard distance < 1 else { return 0 }
            let spread = hollow > 0 ? (distance - hollow) / (distance < hollow ? 0.16 : 1 - hollow) : distance
            let bell = exp(-spread * spread * 4.2)
            return bell * smoothstep(1, 0.72, distance)
        }
    }

    var top: SIMD3<Double>
    var bottom: SIMD3<Double>
    var lights: [Light]

    init(top: SIMD3<Double>, bottom: SIMD3<Double>, lights: [Light]) {
        self.top = top
        self.bottom = bottom
        self.lights = lights
    }

    init(blend: MoodBlend, isDark: Bool) {
        let mood = MoodLight(blend, isDark: isDark)
        let near = mood.near.rgb, far = mood.far.rgb, beside = mood.beside.rgb, horizon = mood.horizon.rgb
        // Pleasant moods are lit from the right and lively ones from higher up, as on the map they're chosen from.
        let place = blend.place
        let side = 0.22 + place.x * 0.72, lift = (place.y - 0.5) * 0.16

        if isDark {
            top = SIMD3(0.024, 0.026, 0.036)
            bottom = SIMD3(0.030, 0.032, 0.046)
            lights = [
                Light(x: 0.5, y: 1.02, width: 1.25, height: 0.90, color: far, strength: 0.96),
                Light(x: 1 - side, y: 0.80 + lift, width: 0.95, height: 0.42, color: beside, strength: 0.46, drift: CGSize(width: 0.09, height: 0.03), period: 34),
                Light(x: side, y: 0.95 + lift, width: 1.05, height: 0.44, color: near, strength: 0.70, drift: CGSize(width: 0.09, height: 0.025), period: 41),
                Light(x: side, y: 1.27, width: 1.55, height: 0.44, color: horizon, strength: 0.34, hollow: 0.74, drift: CGSize(width: 0.05, height: 0), period: 67)
            ]
        } else {
            top = SIMD3(0.972, 0.976, 0.984)
            bottom = SIMD3(0.960, 0.964, 0.976)
            lights = [
                Light(x: 0.5, y: 0.98, width: 1.35, height: 0.92, color: far, strength: 0.96),
                Light(x: 0.98 - side, y: 0.74 + lift, width: 0.92, height: 0.40, color: beside, strength: 0.66, drift: CGSize(width: 0.09, height: 0.03), period: 34),
                Light(x: side, y: 0.88 + lift, width: 1.05, height: 0.42, color: near, strength: 0.86, drift: CGSize(width: 0.09, height: 0.025), period: 41),
                Light(x: 0.45, y: 0.60 + lift, width: 1.0, height: 0.20, color: horizon, strength: 0.55, drift: CGSize(width: 0.10, height: 0.03), period: 53),
                Light(x: 0.46, y: 1.05, width: 0.95, height: 0.20, color: horizon, strength: 0.80, drift: CGSize(width: 0.06, height: 0), period: 67)
            ]
        }
    }

    func color(x: Double, y: Double) -> SIMD3<Double> {
        var result = mix(top, bottom, y)
        for light in lights {
            let dx = (x - light.x) / light.width, dy = (y - light.y) / light.height
            result = mix(result, light.color, light.strength * light.fade((dx * dx + dy * dy).squareRoot()))
        }
        return result
    }
}
