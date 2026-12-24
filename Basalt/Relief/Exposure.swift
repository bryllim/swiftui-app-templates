import CoreGraphics
import Foundation

/// Lights the surface and turns light into pixels.
struct Exposure: Sendable {
    let scene: SandScene
    let lamp: Lamp

    /// How the sand itself behaves, dark or pale.
    private struct Film: Sendable {
        var albedo: Float
        var sky: Float
        var contrast: Float
        var glint: Float
        /// How bright a whole crystal is, next to the sand round it.
        var flash: Float
        var speckle: Float
        /// What the corners fall to.
        var edge: Float
        var tint: SIMD3<Float>

        static let black = Film(albedo: 0.05, sky: 0.075, contrast: 1.32, glint: 2.6, flash: 15, speckle: 0.55, edge: 0.035,
                                tint: SIMD3(0.965, 0.985, 1.03))
        static let ash = Film(albedo: 0.635, sky: 0.70, contrast: 0.52, glint: 0.06, flash: 0.9, speckle: 0.17, edge: 0.88,
                              tint: SIMD3(0.984, 0.992, 1.008))
        /// Pale sand is nearly as bright as it can be, so moonlight on it shows by what it leaves dark.
        static let moonlitAsh = Film(albedo: 0.76, sky: 0.46, contrast: 0.90, glint: 0.06, flash: 0.9, speckle: 0.15, edge: 0.9,
                                     tint: SIMD3(0.984, 0.992, 1.008))
    }

    private struct Occluder: Sendable {
        var x: Float, y: Float
        var outline: Outline
        var extent: Float
        var bounds: Float
    }

    func develop(_ bitmap: Bitmap, heights: Plane, shadows: Plane) {
        let film = scene.isDark ? Film.black : scene.light.cold > 0 ? .moonlitAsh : .ash
        let width = bitmap.width, height = bitmap.height
        let step = 1 / Float(scene.scale), slope = Float(scene.scale) / 2
        let grit = Grit.shared
        let across = Int(scene.origin.x * scene.scale), down = Int(scene.origin.y * scene.scale)
        let poolX = Float(scene.pool.x * scene.size.width), poolY = Float(scene.pool.y * scene.size.height)
        let reach = 1 / Float(scene.reach)
        let stones = scene.plots.filter(\.hasStone).map {
            Occluder(x: Float($0.centre.x), y: Float($0.centre.y), outline: $0.outline, extent: $0.outline.extent, bounds: $0.outline.extent * 5)
        }
        let near = Int(2.6 * scene.scale)
        let curve = ToneCurve(isDark: scene.isDark)
        // In moonlight the brightest grains are almost white and what lies in shadow is blue.
        let cold = Float(scene.light.cold), isMoonlit = cold > 0
        let shaded: SIMD3<Float> = scene.isDark ? SIMD3(0.86, 0.94, 1.06) : SIMD3(0.80, 0.90, 1.04)
        let bright: SIMD3<Float> = scene.isDark ? SIMD3(0.92, 0.965, 1.05) : SIMD3(0.985, 0.998, 1.03)
        eachRow(of: height) { row in
            let above = heights.row(max(row - 1, 0)), here = heights.row(row), below = heights.row(min(row + 1, height - 1))
            let higher = heights.row(max(row - near, 0)), lower = heights.row(min(row + near, height - 1))
            let edge = shadows.row(row), out = bitmap.pixels + row * width
            let y = Float(row) * step
            let toneLine = ((row + down) % grit.tone.side) * grit.tone.side
            let glintLine = ((row + down) % grit.glint.side) * grit.glint.side
            let sparkLine = ((row + down) % grit.spark.side) * grit.spark.side
            grit.spark.values.withUnsafeBufferPointer { sparks in grit.tone.values.withUnsafeBufferPointer { tones in
                grit.glint.values.withUnsafeBufferPointer { glints in
                    for index in 0..<width {
                        let x = Float(index) * step
                        let dx = (here[min(index + 1, width - 1)] - here[max(index - 1, 0)]) * slope
                        let dy = (below[index] - above[index]) * slope
                        let length = 1 / (1 + dx * dx + dy * dy).squareRoot()
                        let facing = max((-dx * lamp.x - dy * lamp.y + lamp.z) * length, 0) / lamp.z
                        var lit = 1 - smooth(0.0, 0.75, edge[index] - here[index])
                        // Hollows see less of the sky and ridges see more.
                        let around = (here[max(index - near, 0)] + here[min(index + near, width - 1)] + higher[index] + lower[index]) / 4
                        let lift = clamp((here[index] - around) * 0.42, -0.62, 0.5)
                        var open = 1 + lift
                        for stone in stones {
                            let (shade, contact) = self.shade(x - stone.x, y - stone.y, of: stone)
                            lit *= shade
                            open *= contact
                        }
                        let px = (x - poolX) * reach, py = scene.isEven ? 0 : (y - poolY) * reach * 0.86
                        let fall = 1 / (1 + (px * px + py * py) * 2.6)
                        let pool = film.edge + (1 - film.edge) * fall * fall
                        let tone = tones[toneLine + (index + across) % grit.tone.side]
                        let crystal = sparks[sparkLine + (index + across) % grit.spark.side]
                        let glint = glints[glintLine + (index + across) % grit.glint.side]
                        // Most grains are alike; a few stand out, pale in black sand and dark in pale.
                        let grain = 1 + tone * film.speckle * (1 + max(scene.isDark ? tone : -tone, 0) * 1.1)
                        // Black sand is printed harder than pale, so that its ridges stand up.
                        let direct = facing * (scene.isDark ? 0.5 + 0.5 * facing : 1) * (1 + lift * 0.35) * lit * lamp.strength * pool
                        let sky = film.sky * open * (0.35 + 0.65 * pool) * (0.75 + 0.25 * length)
                        var light = film.albedo * max(grain, 0.1) * (direct * film.contrast + sky)
                        if glint > 0.9965 { light += film.glint * film.albedo * direct * (glint - 0.9965) * 900 }
                        if crystal > 0 { light += film.flash * film.albedo * direct * crystal }
                        var tint = film.tint
                        if isMoonlit { tint += (shaded + (bright - shaded) * smooth(0.25, 0.75, light) - tint) * cold }
                        out[index] = curve.pixel(light, tint: tint)
                    }
                }
            } }
        }
    }

    /// The stone's shadow and the dark line where it touches.
    @inline(__always)
    private func shade(_ x: Float, _ y: Float, of stone: Occluder) -> (Float, Float) {
        guard abs(x) < stone.bounds, abs(y) < stone.bounds else { return (1, 1) }
        let distance = stone.outline.distance(x, y), radius = stone.outline.radius
        let contact = 1 - 0.75 * (1 / (1 + max(distance, 0) * 14 / radius))
        let tall = radius * 0.62
        var clear = Float(1)
        let flat = (lamp.x * lamp.x + lamp.y * lamp.y).squareRoot()
        let ux = lamp.x / flat, uy = lamp.y / flat
        // A shadow is no wider than the stone and only so long. Looking for one anywhere else would be
        // most of the work of the whole picture.
        let extent = stone.extent, behind = -(x * ux + y * uy)
        guard behind > -extent, behind < extent + tall / lamp.drop * 1.6 + 4, abs(x * uy - y * ux) < extent * 1.15 + 3 else { return (1, contact) }
        // Follow the light back and keep the closest it comes to the stone's top.
        var travelled: Float = 0.8
        for _ in 0..<22 where clear > 0 {
            let qx = x + ux * travelled, qy = y + uy * travelled
            let inside = -stone.outline.distance(qx, qy) / radius
            let dome = tall * (1 - (1 - clamp(inside, -1, 1)) * (1 - clamp(inside, -1, 1))).magnitude.squareRoot()
            let top = inside > 0 ? dome : inside * radius * 1.4
            clear = min(clear, 0.5 + (travelled * lamp.drop - top) / (travelled * 0.16 + 1.2))
            travelled += radius * 0.16
        }
        return (smooth(0, 1, clear), contact)
    }
}

/// Turns an amount of light into a pixel, the way a print does: gently at both ends.
struct ToneCurve: Sendable {
    private let table: [Float]
    private static let steps = 2_048

    init(isDark: Bool) {
        table = (0...Self.steps).map { step in
            let light = Float(step) / Float(Self.steps) * 2
            let printed = isDark ? light * (1 + light * 0.1) / (1 + light * 0.55) : light * (1 + light * 0.28) / (1 + light * 0.36)
            let value = min(printed, 1)
            return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
        }
    }

    @inline(__always)
    func pixel(_ light: Float, tint: SIMD3<Float>) -> UInt32 {
        let place = clamp(light * 0.5, 0, 0.9999) * Float(Self.steps)
        let index = Int(place)
        let value = table.withUnsafeBufferPointer { mix($0[index], $0[index + 1], place - Float(index)) } * 255
        let r = UInt32(clamp(value * tint.x + 0.5, 0, 255)), g = UInt32(clamp(value * tint.y + 0.5, 0, 255)), b = UInt32(clamp(value * tint.z + 0.5, 0, 255))
        return 0xFF00_0000 | r << 16 | g << 8 | b
    }
}
