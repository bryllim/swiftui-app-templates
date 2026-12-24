import CoreGraphics
import simd

/// The cloud by itself, with nothing behind it, for places where it speaks for the app.
public enum Portrait {
    public enum Mood: String, CaseIterable, Sendable {
        /// Nothing here yet.
        case clear
        /// About to begin again.
        case gathering
        case fair, raining, storm
        /// Something went wrong.
        case lost
    }

    /// The part of the cloud's picture a portrait shows, in shares of it: the margins that a sky needs are cut away.
    static let crop = CGRect(x: 0.10, y: 0.10, width: 0.80, height: 0.88)
    /// Width over height of every portrait.
    public static let shape = CGFloat(CloudPlate.wide / CloudPlate.high) * crop.width / crop.height

    /// The light and the cloud of each mood.
    static func moment(_ mood: Mood) -> SkyMoment {
        var moment = SkyMoment(sun: Lamp(across: 0.62, height: 24))
        switch mood {
        case .clear: (moment.clouds, moment.sun) = ([.init(kind: .wisps, amount: 1)], Lamp(across: 0.3, height: 48))
        case .gathering: moment.clouds = [.init(kind: .fair, amount: 0.50)]
        case .fair: moment.clouds = [.init(kind: .fair, amount: 1)]
        case .raining: (moment.clouds, moment.cover, moment.gloom) = ([.init(kind: .fair, amount: 1)], 0.86, 0.36)
        case .storm: (moment.clouds, moment.cover, moment.gloom) = ([.init(kind: .storm, amount: 1)], 0.9, 0.66)
        case .lost: (moment.clouds, moment.cover, moment.gloom) = ([.init(kind: .fog, amount: 1)], 1, 0.1)
        }
        return moment
    }

    /// Draws a mood. `onLight` prints it darker, so that a white cloud still has a shape on a pale ground.
    static func image(_ mood: Mood, onLight: Bool, plates: [(plate: CloudPlate, amount: Float)]) -> CGImage? {
        let moment = moment(mood)
        guard let first = plates.first?.plate, let pixels = CloudPrinter(light: Daylight(moment), strength: strength(mood, onLight)).print(plates) else { return nil }
        let w = first.width, h = first.height
        if mood == .raining || mood == .storm { rain(on: pixels, width: w, height: h, light: onLight ? 0.36 : 0.86, heavy: mood == .storm) }
        if mood == .storm, let glow = CloudPrinter(light: Daylight(moment)).glow(first, amount: onLight ? 0.55 : 0.8) {
            for i in 0..<pixels.count { pixels[i] = UInt8(min(Int(pixels[i]) + Int(glow[i]), i % 4 == 3 ? 255 : Int(pixels[i | 3]) + Int(glow[i | 3]), 255)) }
        }
        if mood == .clear || mood == .storm || mood == .lost { soften(pixels, width: w, height: h, boost: mood == .clear ? 2.4 : 1) }
        let cut = CGRect(x: crop.minX * CGFloat(w), y: crop.minY * CGFloat(h), width: crop.width * CGFloat(w), height: crop.height * CGFloat(h)).integral
        return Pictures.image(pixels, width: w, height: h, opaque: false)?.cropping(to: cut)
    }

    private static func strength(_ mood: Mood, _ onLight: Bool) -> Float {
        guard onLight else { return mood == .storm ? 0.62 : mood == .raining ? 0.80 : 1 }
        return switch mood {
        case .clear: 0.20
        case .gathering, .fair: 0.68
        case .raining: 0.72
        case .storm: 0.56
        case .lost: 0.70
        }
    }

    /// Clouds that run past the picture thin out before its sides instead of being cut off. `boost` thickens the faintest.
    private static func soften(_ pixels: Pixels, width: Int, height: Int, boost: Float) {
        let left = Float(crop.minX), right = Float(crop.maxX), wear = Wear.map(width, height)
        for column in 0..<width {
            let x = Float(column) / Float(width), side = min(x - left, right - x)
            for row in 0..<height {
                let i = (row * width + column) * 4, a = Float(pixels[i + 3]) / 255
                guard a > 0 else { continue }
                let k = Noise.smooth(0.0, 0.10, side - 0.15 * wear.at[row * width + column]) * min(boost, 1 / a)
                for c in 0..<4 { pixels[i + c] = UInt8(min(Float(pixels[i + c]) * k, 255)) }
            }
        }
    }

    /// Streaks falling out of the base, thinning before they reach the bottom of the picture.
    private static func rain(on pixels: Pixels, width: Int, height: Int, light: Float, heavy: Bool) {
        var dice = Dice(heavy ? 12 : 8)
        let scale = Float(width) / 720
        for _ in 0..<(heavy ? 170 : 120) {
            let u = dice.roll(-1, 1) * dice.roll(0.55, 1), x = Float(width) * (0.5 + u * 0.26)
            let top = Float(height) * dice.roll(0.66, 0.82), length = dice.roll(26, 78) * scale, strong = dice.roll(0.18, 0.72), wide = max(dice.roll(0.7, 1.3) * scale, 0.6)
            for s in 0..<Int(length) {
                let along = Float(s) / length, y = Int(top) + s
                guard y < height else { break }
                let low = 1 - Noise.smooth(0.80, 0.97, Float(y) / Float(height)), a = strong * sin(.pi * pow(along, 1.5)) * low
                let cx = x - Float(s) * 0.07
                for d in -2...2 {
                    let column = Int(cx) + d, off = abs(Float(column) + 0.5 - cx) / wide
                    guard off < 1, column >= 0, column < width else { continue }
                    let i = (y * width + column) * 4, k = a * (1 - off)
                    for c in 0..<4 {
                        let tint: Float = c == 3 ? 1 : light * (c == 2 ? 1.06 : c == 0 ? 0.94 : 1)
                        pixels[i + c] = UInt8(min(Float(pixels[i + c]) * (1 - k) + tint * k * 255, 255))
                    }
                }
            }
        }
    }
}

extension SkyStudio {
    /// A portrait at the size it is needed. Small ones are printed from the sketch, which is plenty at that size.
    public func portrait(_ mood: Portrait.Mood, onLight: Bool, small: Bool) async -> CGImage? {
        var plates: [(plate: CloudPlate, amount: Float)] = []
        for part in Portrait.moment(mood).clouds { await plates.append((small ? sketch(for: part.kind) : plate(for: part.kind), part.amount)) }
        return Portrait.image(mood, onLight: onLight, plates: plates)
    }
}
