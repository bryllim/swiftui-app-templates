import simd

/// Where a light stands in the window. `across` runs from -1 at the left edge to 1 at the right;
/// `height` is the real height above the horizon in degrees.
public struct Lamp: Sendable, Equatable {
    public var across: Float
    public var height: Float

    public init(across: Float, height: Float) {
        self.across = across
        self.height = height
    }

    /// Every cloud is lit once from each of these places; anywhere between is a blend of the nearest four.
    static let acrossKeys: [Float] = [-1, -0.5, 0, 0.5, 1]
    static let heightKeys: [Float] = [-4, 5, 17, 36, 65]
    static var keys: [Lamp] { heightKeys.flatMap { h in acrossKeys.map { Lamp(across: $0, height: h) } } }

    /// Direction from the cloud to the light, with x right, y up and z towards the viewer.
    /// Low lights stand behind the cloud, which rims it with silver. High ones come round to the front, as the
    /// sun does when it climbs out of the picture, so the middle of the day shows a white face.
    /// Even noon leans a little to one side, or the cloud would lose its shape.
    var direction: SIMD3<Float> {
        let a = height * .pi / 180
        let round = Noise.smooth(8, 50, height)
        return simd_normalize(SIMD3(across * (1.05 - 0.35 * round) + 0.22 * round, sin(a) * 1.15 + 0.03, Noise.mix(-0.42, 0.20, t: round)))
    }

    /// How strongly thin cloud near the light catches fire with it. Only a low light does this.
    var rim: Float { 1 - Noise.smooth(20, 55, height) }

    /// Where the light appears, in the units a cloud is built in.
    var place: SIMD2<Float> { SIMD2(across * 1.12, (height - 19) * 0.055) }

    /// The four stored lights around this one and how much of each to use.
    var blend: [(key: Int, share: Float)] {
        func between(_ keys: [Float], _ v: Float) -> (Int, Float) {
            let last = keys.count - 2
            let i = keys.dropFirst().firstIndex { v < $0 }.map { min($0 - 1, last) } ?? last
            return (i, min(max((v - keys[i]) / (keys[i + 1] - keys[i]), 0), 1))
        }
        let (x, fx) = between(Self.acrossKeys, across), (y, fy) = between(Self.heightKeys, height)
        let w = Self.acrossKeys.count
        return [(y * w + x, (1 - fx) * (1 - fy)), (y * w + x + 1, fx * (1 - fy)), ((y + 1) * w + x, (1 - fx) * fy), ((y + 1) * w + x + 1, fx * fy)]
            .filter { $0.1 > 0.004 }
    }
}
