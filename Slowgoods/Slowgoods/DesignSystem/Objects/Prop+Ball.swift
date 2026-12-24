import Foundation
import LatheStudio

extension Prop {
    /// The shop's mark: a polished steel ball. Dull, it is the same ball breathed on.
    static func steelBall(isDull: Bool) -> Prop {
        let ball = (0...12).map { step -> Profile.Knot in
            let turn = Double.pi * Double(step) / 12
            return .flow(Float(max(sin(turn), 0)) * 5, 5 - 5 * Float(cos(turn)))
        }
        return Prop([.turned(ball, isDull ? .polished(0x86888B, rough: 0.6) : .polished(0xE4E6E8, rough: 0.0))], pitch: 0.2)
    }
}
