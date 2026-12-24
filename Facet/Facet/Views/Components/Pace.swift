import Lapidary

/// Decides how much work goes into each picture of a moving stone, from how long the last ones took.
struct Pace {
    /// Seconds of the graphics processor's time one frame may take. A frame at 60 a second has 16.7 ms, and the rest of
    /// the screen has to be drawn in it as well.
    private static let budget = 0.0095
    private var rung = 0
    private var usual: Double?
    private var held = 0

    var step: MetalTracer.Pace { MetalTracer.Pace.ladder[rung] }

    /// Moves down after a few slow frames, and up only when there is a great deal of time to spare, so that the
    /// sharpness does not flutter.
    mutating func note(_ spent: Double) {
        usual = (usual ?? spent) * 0.7 + spent * 0.3
        held += 1
        guard let usual, held > 5 else { return }
        let next = usual > Self.budget ? rung + 1 : usual < Self.budget * 0.28 ? rung - 1 : rung
        guard next != rung, MetalTracer.Pace.ladder.indices.contains(next) else { return }
        (rung, held, self.usual) = (next, 0, nil)
    }

    /// The same for drafts made on the processor, which can only be given fewer pixels.
    static func side(after milliseconds: Double, at side: Int, most: Int) -> Int {
        let ratio = 10 / max(milliseconds, 0.1)
        guard ratio < 0.85 || ratio > 1.7 else { return side }
        let wanted = Double(side) * min(max(ratio.squareRoot(), 0.8), 1.12)
        return min(max(Int(wanted / 12) * 12, min(260, most)), most)
    }
}
