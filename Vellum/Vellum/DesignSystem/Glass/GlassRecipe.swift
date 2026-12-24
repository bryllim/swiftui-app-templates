import Foundation

/// Everything that decides how a piece of glass looks, and nothing else. Two views asking for the same recipe
/// share one picture. The numbers are rounded, so differences nobody could see don't cost a new one.
struct GlassRecipe: Hashable, Sendable {
    let form: GlassForm
    let blend: MoodBlend
    /// Direction towards the light, in radians, y down.
    let lightAngle: Double
    /// Where the glass is on the screen, 0...1 each way.
    let place: MapPoint
    let isDark: Bool
    /// Width of the picture in pixels.
    let side: Int

    init(form: GlassForm, blend: MoodBlend, lightAngle: Double, place: MapPoint, isDark: Bool, side: Int) {
        func rounded(_ value: Double, _ steps: Double) -> Double { (value * steps).rounded() / steps }
        var form = form
        form.values = form.values.map { rounded($0, 200) }
        self.form = form
        self.blend = MoodBlend(shares: blend.shares.map { rounded($0, 100) })
        self.lightAngle = rounded(lightAngle, 50)
        self.place = MapPoint(x: rounded(place.x, 20), y: rounded(place.y, 20))
        self.isDark = isDark
        self.side = side
    }

    /// The same glass in a smaller picture.
    func limited(to side: Int) -> GlassRecipe {
        GlassRecipe(form: form, blend: blend, lightAngle: lightAngle, place: place, isDark: isDark, side: min(side, self.side))
    }
}
