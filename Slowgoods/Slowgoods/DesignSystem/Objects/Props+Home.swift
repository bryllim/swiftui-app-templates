import Foundation
import LatheStudio

extension Prop {
    static func stool(_ main: Finish, _: Finish) -> Prop {
        let wood = main.material
        func leg(_ turn: Float) -> Part {
            let (s, c) = (sinf(turn), cosf(turn))
            return .rod([.init(9.0 * s, 40.8, 9.0 * c, r: 1.35), .init(11.6 * s, 26, 11.6 * c, r: 1.75), .init(16.0 * s, 0.7, 16.0 * c, r: 1.1)], wood)
        }
        func rung(_ from: Float, _ height: Float) -> Part {
            let to = from + 2.094, r = 9.0 + (40.8 - height) * 0.172
            return .rod([.init(r * sinf(from), height, r * cosf(from), r: 0.72), .init(r * (sinf(from) + sinf(to)) / 2, height, r * (cosf(from) + cosf(to)) / 2, r: 0.95),
                         .init(r * sinf(to), height, r * cosf(to), r: 0.72)], wood)
        }
        return Prop([.turned([.flow(0, 40.2), .edge(13.6, 40.2, round: 0.8), .edge(16.4, 42.0, round: 0.7), .edge(16.0, 43.8, round: 0.7), .flow(10, 43.1), .flow(0, 42.7)], wood.grain(1, 0, 0.25)),
                     leg(0.3), leg(2.394), leg(4.489), rung(0.3, 17), rung(2.394, 14.5), rung(4.489, 19.5)], pitch: 0.2)
    }

    static func clock(_ main: Finish, _ accent: Finish) -> Prop {
        let lying = Float.pi / 2, centre: Float = 12.0
        let dark = Material.enamel(0x141416, rough: 0.35)
        let ticks = (0..<12).map { hour -> Part in
            let a = Float(hour) * .pi / 6, (s, c) = (sinf(a), cosf(a)), long: Float = hour % 3 == 0 ? 7.6 : 8.4
            return .rod([.init(long * s, centre + long * c, 2.32, r: 0.11), .init(9.2 * s, centre + 9.2 * c, 2.32, r: 0.11)], dark)
        }
        let hand: Float = 5.25
        return Prop([.turned([.flow(0, -2.6), .edge(10.7, -2.6, round: 0.7), .flow(11.2, 0), .edge(11.2, 2.9, round: 0.25), .edge(10.5, 2.9, round: 0.12), .edge(10.4, 1.0, round: 0.1), .flow(0, 1.0)],
                             main.material).leaning(x: lying).moved(0, centre, 0),
                     // The dial is dished a little, which is what gives a flat face some shade.
                     .turned([.flow(0, 1.4), .edge(10.35, 2.12, round: 0.02), .edge(10.33, 2.24, round: 0.02), .flow(5, 1.75), .flow(0, 1.6)], accent.material.luminous(0.3)).leaning(x: lying).moved(0, centre, 0),
                     .turned([.flow(0, 1.6), .edge(0.62, 1.6, round: 0.02), .edge(0.62, 2.75, round: 0.12), .flow(0, 2.75)], dark).leaning(x: lying).moved(0, centre, 0),
                     .rod([.init(-1.6 * sinf(hand), centre - 1.6 * cosf(hand), 2.55, r: 0.24), .init(7.7 * sinf(hand), centre + 7.7 * cosf(hand), 2.55, r: 0.15)], dark),
                     .rod([.init(-5.2, 0.95, -1.9, r: 0.95), .init(-5.2, 0.95, 2.1, r: 0.95)], main.material),
                     .rod([.init(5.2, 0.95, -1.9, r: 0.95), .init(5.2, 0.95, 2.1, r: 0.95)], main.material)] + ticks, pitch: 0.1)
    }

    static func hourglass(_ main: Finish, _: Finish) -> Prop {
        let wood = main.material
        func cap(_ height: Float) -> Part {
            .turned([.flow(0, 0), .edge(5.3, 0, round: 0.35), .edge(5.3, 1.5, round: 0.35), .flow(0, 1.5)], wood.grain(1, 0.04, 0.3)).moved(0, height, 0)
        }
        func post(_ turn: Float) -> Part {
            .rod([.init(4.5 * sinf(turn), 1.2, 4.5 * cosf(turn), r: 0.26), .init(4.5 * sinf(turn), 19.6, 4.5 * cosf(turn), r: 0.26)], .brushed(0xCFA862))
        }
        let sand = Material.sand(0xE4DBC8, 0xB9AB92)
        return Prop([cap(0), cap(19.3),
                     .turned([.flow(0, 1.52), .edge(2.4, 1.52, round: 0.3), .flow(3.55, 4.0), .flow(3.2, 7.2), .flow(1.1, 9.7), .flow(0.42, 10.4), .flow(1.1, 11.1), .flow(3.2, 13.6), .flow(3.55, 16.8), .edge(2.4, 19.28, round: 0.3),
                              .edge(2.2, 19.28, round: 0.05), .flow(3.35, 16.8), .flow(3.0, 13.6), .flow(0.9, 11.1), .flow(0.26, 10.4), .flow(0.9, 9.7), .flow(3.0, 7.2), .flow(3.35, 4.0), .edge(2.25, 1.75, round: 0.3), .flow(0, 1.75)],
                             .glass(0xDDE4E0)),
                     .turned([.flow(0, 1.8), .edge(2.2, 1.8, round: 0.2), .flow(3.22, 3.7), .edge(3.3, 4.3, round: 0.08), .flow(1.6, 5.3), .flow(0, 6.0)], sand),
                     .turned([.flow(0, 10.45), .flow(0.22, 10.5), .flow(0.84, 11.12), .edge(2.62, 13.1, round: 0.08), .flow(1.4, 12.75), .flow(0, 12.35)], sand),
                     post(0.5), post(0.5 + 2.094), post(0.5 + 4.189)], pitch: 0.15)
    }

    static func floorCushion(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.6), .flow(12, 0.1), .edge(21.5, 0.8, round: 2.5), .flow(25.6, 6.6), .edge(21.5, 13.2, round: 2.5), .flow(12, 14.4), .flow(3.5, 13.2), .flow(0, 11.8)], main.material) { angle, height, radius in
            // Sixteen panels, pulled in at every seam.
            let seam = powf(abs(cosf(angle * 8)), 14), full = min(radius / 14, 1)
            return radius - (0.75 * seam * full) + 0.22 * sinf(angle * 3 + height * 0.2) * full
        },
              .turned([.flow(0, 11.2), .edge(1.5, 11.6, round: 0.3), .flow(1.75, 12.3), .flow(1.1, 12.8), .flow(0, 12.95)], accent.material)], pitch: 0.3)
    }

    static func rolledThrow(_ main: Finish, _ accent: Finish) -> Prop {
        let flat = Float.pi / 2, radius: Float = 7.6, half: Float = 17
        // The rolled ends: layers, each standing a little proud of the gap beside it.
        func end(_ sign: Float) -> [Profile.Knot] {
            (0..<9).flatMap { layer -> [Profile.Knot] in
                let r = radius - 0.35 - Float(layer) * 0.82
                return [.flow(r, sign * (half + 0.22 - 0.05 * Float(layer))), .flow(max(r - 0.41, 0.05), sign * (half - 0.38 - 0.05 * Float(layer)))]
            }
        }
        let outline: [Profile.Knot] = [.flow(0, -half + 0.6)] + end(-1).reversed() + [.edge(radius, -half + 0.1, round: 0.4), .flow(radius + 0.12, 0), .edge(radius, half - 0.1, round: 0.4)] + end(1) + [.flow(0, half - 0.6)]
        func strap(_ x: Float) -> Part {
            .turned([.edge(radius - 0.2, x - 0.95, round: 0.05), .edge(radius + 0.42, x - 0.95, round: 0.1), .edge(radius + 0.42, x + 0.95, round: 0.08), .edge(radius - 0.2, x + 0.95, round: 0.05)], .leather(0x5E3A24))
                .leaning(z: flat).moved(0, radius + 0.3, 0)
        }
        return Prop([.turned(outline, main.wool(accent)) { angle, height, r in
            // It sags where it lies, and the last fold makes an edge.
            let fold = expf(-powf(Prop.gap(angle, 0.9) / 0.05, 2)) * 0.12
            return r > radius - 1 ? r + 0.10 * sinf(height * 0.5 + angle * 2) - fold : r
        }.leaning(z: flat).moved(0, radius + 0.1, 0), strap(-6.8), strap(6.8)], pitch: 0.2)
    }

    static func potBrush(_ main: Finish, _: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.02), .edge(3.55, 0, round: 0.1), .flow(3.3, 1.4), .edge(2.85, 3.0, round: 0.05), .flow(0, 3.0)], .bristle(0xD8BE92, 0x6E5230)),
              .turned([.flow(0, 2.8), .edge(3.2, 2.85, round: 0.25), .edge(3.45, 3.9, round: 0.5), .flow(2.4, 5.1), .flow(1.45, 6.5), .flow(1.85, 8.2), .flow(1.75, 9.6), .flow(0, 10.4)], main.material)], pitch: 0.19)
    }

    static func soapBottle(_ main: Finish, _: Finish) -> Prop {
        let steel = Material.brushed(0xCACBCC)
        return Prop([.turned([.flow(0, 0.15), .edge(3.7, 0, round: 0.5), .flow(3.95, 4), .flow(3.95, 10.4), .edge(3.4, 13.0, round: 1.3), .edge(1.5, 13.9, round: 0.35), .edge(1.45, 15.0, round: 0.1), .edge(1.25, 15.0, round: 0.05),
                              .edge(1.25, 13.7, round: 0.3), .edge(3.1, 12.8, round: 1.2), .flow(3.68, 10.4), .flow(3.68, 4), .edge(3.4, 0.95, round: 0.6), .flow(0, 0.85)], main.material),
                     .turned([.flow(0, 14.3), .edge(1.72, 14.3, round: 0.08), .edge(1.72, 15.9, round: 0.16), .edge(0.62, 16.0, round: 0.1), .edge(0.6, 17.0, round: 0.05), .edge(0.32, 17.0, round: 0.03), .edge(0.32, 18.6, round: 0.03), .flow(0, 18.6)], steel),
                     .turned([.flow(0, 18.5), .edge(0.95, 18.5, round: 0.08), .edge(0.95, 19.3, round: 0.12), .flow(0, 19.3)], steel),
                     .rod([.init(0.2, 18.95, 0, r: 0.3), .init(-2.6, 19.0, 0, r: 0.28), .init(-4.1, 18.6, 0, r: 0.26)], steel),
                     .rod([.init(0, 14.3, 0, r: 0.16), .init(0.1, 7, 0, r: 0.16), .init(0.5, 1.2, 0, r: 0.16)], .enamel(0xE8E6E1))], pitch: 0.14)
    }

    static func wateringCan(_ main: Finish, _: Finish) -> Prop {
        let metal = main.material, bright = Material.polished(0xCACBCC, rough: 0.16)
        return Prop([.turned([.flow(0, 0.2), .edge(9.4, 0, round: 0.35), .edge(9.6, 13.2, round: 0.5), .edge(6.2, 14.6, round: 0.5), .edge(6.0, 15.8, round: 0.1), .edge(5.75, 15.8, round: 0.08),
                              .edge(5.9, 13.9, round: 0.3), .edge(9.0, 12.6, round: 0.4), .edge(9.0, 1, round: 0.4), .flow(0, 1)], metal),
                     .rod([.init(-8.6, 3.0, 0, r: 1.5), .init(-12.4, 4.7, 0, r: 1.05), .init(-17.0, 11.6, 0, r: 0.78), .init(-22.4, 19.6, 0, r: 0.62)], bright),
                     .turned([.flow(0, -0.2), .edge(0.72, -0.1, round: 0.1), .edge(1.9, 1.9, round: 0.12), .flow(0, 2.2)], .brushed(0xCFA862)).leaning(z: 0.6).moved(-22.5, 19.7, 0),
                     .rod([.init(-5.4, 14.6, 0, r: 0.5), .init(-3.6, 21.0, 0, r: 0.52), .init(4.6, 24.0, 0, r: 0.55), .init(13.0, 19.0, 0, r: 0.55), .init(14.4, 10.6, 0, r: 0.52), .init(9.3, 5.0, 0, r: 0.5)], bright, flatness: 1.6)], pitch: 0.17)
    }
}
