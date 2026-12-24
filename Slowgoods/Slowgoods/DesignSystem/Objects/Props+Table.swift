import Foundation
import LatheStudio

extension Prop {
    static let clay: UInt32 = 0xA98868

    /// How far an angle is from another, the short way round.
    static func gap(_ angle: Float, _ other: Float) -> Float {
        let turn = 2 * Float.pi
        let apart = (angle - other).truncatingRemainder(dividingBy: turn)
        return apart > .pi ? apart - turn : apart < -.pi ? apart + turn : apart
    }

    static func shoulderVase(_ main: Finish, _: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.25), .edge(3.0, 0.25, round: 0.1), .edge(3.5, 0, round: 0.15), .edge(3.9, 0.3, round: 0.3),
                       .flow(5.9, 7), .flow(7.7, 15), .flow(7.75, 19.2), .flow(5.3, 23.1), .flow(2.0, 24.9), .flow(1.45, 26.6),
                       .edge(2.35, 28.4, round: 0.14), .edge(2.05, 28.4, round: 0.14), .flow(1.1, 26.6), .edge(1.3, 24.6, round: 0.5), .flow(0, 24.4)],
                      main.material.bare(below: 1.5, clay: clay))], pitch: 0.15)
    }

    static func moonJar(_ main: Finish, _: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.4), .edge(4.6, 0.4, round: 0.15), .edge(5.2, 0, round: 0.15), .edge(5.5, 0.5, round: 0.4),
                       .flow(10.5, 4.6), .flow(13.05, 10.4), .flow(13.15, 15.4), .flow(10.3, 21.6), .edge(5.9, 25.2, round: 0.8),
                       .edge(5.75, 26.5, round: 0.2), .edge(5.3, 26.5, round: 0.2), .edge(5.2, 25.0, round: 0.6), .flow(9.4, 21.4), .flow(12.2, 14), .flow(9.6, 4.8), .flow(0, 1.4)],
                      main.material) { angle, height, radius in
            // Two bowls joined at the belly, and never quite in line.
            let seam = expf(-powf((height - 13.4) / 2.2, 2)) * 0.03
            return radius * (1 + 0.007 * sinf(angle * 2 + height * 0.12)) + (radius > 11 ? seam : 0)
        }], pitch: 0.17)
    }

    static func mug(_ main: Finish, _: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.3), .edge(2.7, 0.3, round: 0.1), .edge(3.1, 0, round: 0.12), .edge(3.45, 0.3, round: 0.25),
                       .flow(4.15, 1.9), .flow(4.3, 4.6), .flow(4.2, 7.3), .edge(4.25, 9.2, round: 0.13), .edge(3.95, 9.2, round: 0.13),
                       .flow(3.88, 7), .flow(3.92, 3), .edge(3.3, 0.9, round: 1.0), .flow(0, 0.75)],
                      main.material.bare(below: 1.15, clay: clay)),
              .rod([.init(4.0, 7.35, 0, r: 0.72), .init(5.4, 7.75, 0, r: 0.6), .init(6.75, 6.7, 0, r: 0.56), .init(6.95, 4.9, 0, r: 0.55),
                    .init(5.95, 3.2, 0, r: 0.56), .init(4.0, 2.45, 0, r: 0.7)], main.material, flatness: 0.52)], pitch: 0.3)
    }

    static func bowl(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.7), .edge(2.7, 0.6, round: 0.15), .edge(3.0, 0, round: 0.12), .edge(3.5, 0, round: 0.12), .edge(3.6, 0.95, round: 0.3),
                       .flow(6.6, 2.5), .flow(9.6, 5.4), .edge(11.2, 9.0, round: 0.14), .edge(10.9, 9.05, round: 0.14),
                       .flow(9.2, 5.7), .flow(6.2, 2.9), .flow(3, 1.75), .flow(0, 1.45)], main.material.bare(below: 1.5, clay: clay)),
              .turned([.edge(10.86, 8.95, round: 0.01), .edge(10.84, 8.99, round: 0.01), .flow(9.12, 5.76), .flow(6.15, 2.98), .flow(3, 1.83), .flow(0, 1.53)], accent.material)],
             pitch: 0.36)
    }

    static func jug(_ main: Finish, _: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.3), .edge(4.0, 0.3, round: 0.1), .edge(4.5, 0, round: 0.15), .edge(5.0, 0.35, round: 0.35),
                       .flow(6.5, 3.6), .flow(6.75, 7.4), .flow(5.3, 13), .flow(4.35, 16.6), .edge(4.75, 20.4, round: 0.13), .edge(4.45, 20.4, round: 0.13),
                       .flow(4.05, 16.6), .flow(4.95, 13), .flow(6.35, 7.4), .flow(5.6, 2.6), .flow(0, 1)],
                      main.material.bare(below: 1.4, clay: clay)) { angle, height, radius in
            let rise = powf(max((height - 14.5) / 6, 0), 1.6), away = gap(angle, -.pi / 2)
            return radius + rise * (2.3 * expf(-powf(away / 0.36, 2)) - 0.42 * expf(-powf((abs(away) - 0.85) / 0.38, 2)))
        },
              .rod([.init(4.2, 18.7, 0, r: 0.95), .init(6.2, 19.4, 0, r: 0.8), .init(8.5, 17.4, 0, r: 0.72), .init(9.1, 13.4, 0, r: 0.7),
                    .init(8.0, 9.6, 0, r: 0.74), .init(6.0, 8.0, 0, r: 0.95)], main.material, flatness: 0.45)], pitch: 0.2)
    }

    static func plates(_ main: Finish, _ accent: Finish) -> Prop {
        func plate(_ radius: Float, _ height: Float, _ finish: Finish) -> Part {
            let r = radius
            return .turned([.flow(0, 0.25), .edge(r * 0.55, 0.25, round: 0.08), .edge(r * 0.6, 0, round: 0.1), .edge(r * 0.66, 0.1, round: 0.2),
                            .flow(r * 0.86, 0.75), .edge(r, 1.75, round: 0.11), .edge(r - 0.14, 1.98, round: 0.11), .flow(r * 0.84, 1.12), .edge(r * 0.68, 0.62, round: 0.8), .flow(0, 0.55)],
                           finish.material).moved(0, height, 0)
        }
        return Prop([plate(13.4, 0, main), plate(13.35, 1.25, main), plate(13.45, 2.5, main), plate(10.3, 3.72, accent), plate(10.25, 4.95, accent)], pitch: 0.24)
    }

    static func teapot(_ main: Finish, _ accent: Finish) -> Prop {
        let glaze = main.material
        return Prop([.turned([.flow(0, 0.3), .edge(4.0, 0.3, round: 0.1), .edge(4.4, 0, round: 0.12), .edge(4.8, 0.4, round: 0.4), .flow(7.9, 3.0), .flow(9.0, 6.2),
                              .flow(7.6, 9.6), .edge(4.3, 11.35, round: 0.35), .edge(4.0, 11.2, round: 0.15), .flow(0, 11.1)], glaze.bare(below: 1.2, clay: clay)),
                     .turned([.flow(0, 11.2), .edge(3.95, 11.2, round: 0.08), .edge(4.05, 11.55, round: 0.16), .flow(2.6, 12.2), .edge(0.85, 12.6, round: 0.3),
                              .flow(0.75, 13.1), .flow(1.35, 13.9), .flow(1.1, 14.55), .flow(0, 14.75)], glaze),
                     .rod([.init(-6.4, 4.6, 0, r: 2.3), .init(-9.2, 6.0, 0, r: 1.6), .init(-11.4, 8.6, 0, r: 1.05), .init(-13.3, 11.3, 0, r: 0.82)], glaze),
                     .rod([.init(-13.18, 11.13, 0, r: 0.6), .init(-13.66, 11.82, 0, r: 0.6)], .enamel(0x0B0B0B, rough: 0.6)),
                     .rod([.init(6.7, 9.6, 0, r: 0.5), .init(8.3, 14.0, 0, r: 0.56), .init(5.6, 19.2, 0, r: 0.72), .init(0, 21.2, 0, r: 0.8),
                           .init(-5.6, 19.2, 0, r: 0.72), .init(-8.3, 14.0, 0, r: 0.56), .init(-6.7, 9.6, 0, r: 0.5)], accent.material)], pitch: 0.2)
    }

    static func carafe(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.1), .edge(5.0, 0, round: 0.7), .flow(5.75, 3.0), .flow(5.7, 9.5), .flow(3.4, 15.4), .flow(2.35, 18.8), .edge(2.75, 23.2, round: 0.14),
                       .edge(2.5, 23.2, round: 0.14), .flow(2.1, 18.8), .flow(3.1, 15.4), .flow(5.4, 9.4), .flow(5.45, 3.4), .edge(4.6, 1.3, round: 0.9), .flow(0, 1.15)], main.material),
              .turned([.flow(0, 21.4), .edge(2.1, 21.5, round: 0.25), .edge(2.45, 23.25, round: 0.1), .flow(3.0, 25.3), .flow(2.1, 27.4), .flow(0, 28.0)], accent.material)], pitch: 0.15)
    }
}
