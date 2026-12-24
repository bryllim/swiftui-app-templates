import Foundation
import LatheStudio

extension Prop {
    static func domeLamp(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.1), .edge(8.6, 0, round: 0.25), .edge(8.6, 1.4, round: 0.4), .edge(1.05, 1.9, round: 1.2), .edge(1.05, 20, round: 0.1), .flow(0, 20)], accent.material),
              .turned([.flow(0, 19.9), .edge(13.7, 19.6, round: 0.35), .flow(14.9, 21.9), .flow(13.6, 27.6), .flow(8.4, 32.6), .flow(0, 34.6)], .enamel(0xFBF6EC, rough: 0.12).glowing(main == .chalk ? 1.05 : 0.8)),
              .turned([.flow(0, 34.4), .edge(0.75, 34.45, round: 0.1), .edge(0.75, 35.2, round: 0.2), .flow(0, 35.3)], accent.material)],
             lamps: [Lamp(0, 24, 0, strength: 1.5)], pitch: 0.1)
    }

    static func linenLamp(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.2), .edge(5.2, 0, round: 0.25), .edge(5.7, 0.6, round: 0.4), .flow(8.8, 5.2), .flow(9.3, 9.4), .flow(6.6, 14.8), .flow(2.2, 18.2), .edge(1.7, 20.6, round: 0.2), .flow(0, 20.6)],
                      accent.material),
              .turned([.flow(0, 20.5), .edge(1.0, 20.5, round: 0.1), .flow(0.85, 25), .flow(0, 25.2)], .brushed(0xCFA862)),
              .turned([.edge(12.9, 23.2, round: 0.06), .edge(13.15, 23.2, round: 0.08), .flow(11.9, 32), .edge(10.7, 40.4, round: 0.08), .edge(10.45, 40.4, round: 0.06), .flow(11.65, 32), .edge(12.9, 23.25, round: 0.06)],
                      main.material.glowing(0.95))],
             lamps: [Lamp(0, 31, 0, strength: 1.5)], pitch: 0.07)
    }

    static func candlesticks(_ main: Finish, _: Finish) -> Prop {
        func stick(_ height: Float, _ candle: Float, _ x: Float, _ z: Float) -> [Part] {
            let h = height
            return [.turned([.flow(0, 0.1), .edge(4.4, 0, round: 0.16), .edge(4.4, 0.55, round: 0.2), .edge(0.6, 1.1, round: 1.4), .edge(0.6, h - 1.0, round: 0.35),
                             .edge(1.55, h - 0.9, round: 0.12), .edge(1.55, h + 0.5, round: 0.12), .edge(1.25, h + 0.5, round: 0.08), .flow(0, h - 0.4)], main.material).moved(x, 0, z),
                    .turned([.flow(0, h - 0.5), .edge(1.12, h - 0.5, round: 0.05), .flow(1.1, h + candle / 2), .edge(1.05, h + candle, round: 0.3), .flow(0.5, h + candle - 0.1), .flow(0, h + candle - 0.2)],
                            .wax(0xEFE9DC)).moved(x, 0, z),
                    .rod([.init(x, h + candle - 0.3, z, r: 0.09), .init(x + 0.05, h + candle + 0.4, z, r: 0.085), .init(x + 0.22, h + candle + 0.95, z, r: 0.07)], .enamel(0x17130F, rough: 0.9))]
        }
        return Prop(stick(17, 12, -3.4, 0.6) + stick(9.5, 9.5, 5.0, 2.2), pitch: 0.17)
    }

    static func paperLantern(_ main: Finish, _ accent: Finish) -> Prop {
        let radius: Float = 16, centre: Float = 18.6
        let globe = (0...12).map { step -> Profile.Knot in
            let a = -Float.pi / 2 * 0.92 + Float(step) / 12 * .pi * 0.92
            return .flow(radius * cosf(a), centre + radius * 0.94 * sinf(a))
        }
        func leg(_ turn: Float) -> Part {
            let (s, c) = (sinf(turn), cosf(turn))
            return .rod([.init(6.2 * s, 6.4, 6.2 * c, r: 0.42), .init(8.8 * s, 0.35, 8.8 * c, r: 0.32)], accent.material)
        }
        return Prop([.turned([.flow(0, globe[0].height)] + globe + [.flow(0, globe[12].height)], main.material.glowing(0.95)) { _, height, r in
            // Wire hoops, evenly spaced over the curve, with the paper drawn in between them.
            let around = asinf(min(max((height - centre) / (radius * 0.94), -1), 1))
            return r < 3 ? r : r - 0.24 * powf(abs(sinf(around * 21)), 0.75)
        }, leg(0.5), leg(0.5 + 2.094), leg(0.5 + 4.189)], lamps: [Lamp(0, 18.6, 0, strength: 1.45)], pitch: 0.12)
    }
}
