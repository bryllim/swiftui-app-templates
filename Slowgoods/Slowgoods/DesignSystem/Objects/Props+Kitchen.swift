import Foundation
import LatheStudio

extension Prop {
    static func kettle(_ main: Finish, _ accent: Finish) -> Prop {
        let metal = main.material
        return Prop([.turned([.flow(0, 0.2), .edge(8.6, 0, round: 0.35), .edge(9.3, 0.9, round: 0.6), .flow(8.9, 5), .flow(7.6, 10.4), .edge(5.5, 14.0, round: 0.7), .edge(4.4, 14.25, round: 0.1), .flow(0, 14.2)], metal),
                     .turned([.flow(0, 14.2), .edge(4.3, 14.3, round: 0.06), .edge(4.3, 14.75, round: 0.2), .flow(2.4, 15.2), .edge(0.6, 15.35, round: 0.1), .edge(0.55, 15.9, round: 0.05), .flow(0, 15.9)], metal),
                     .turned([.flow(0, 15.8), .edge(1.0, 15.85, round: 0.2), .flow(1.5, 16.7), .flow(1.2, 17.5), .flow(0, 17.8)], accent.material),
                     .rod([.init(-8.0, 3.2, 0, r: 1.15), .init(-11.2, 4.6, 0, r: 0.85), .init(-12.0, 8.6, 0, r: 0.62), .init(-12.5, 12.6, 0, r: 0.55), .init(-15.0, 14.6, 0, r: 0.5)], .polished(0xCACBCC, rough: 0.12)),
                     .rod([.init(-6.6, 12.2, 0, r: 0.3), .init(-7.6, 16.6, 0, r: 0.3), .init(-5.4, 21.0, 0, r: 0.3), .init(0, 22.6, 0, r: 0.3),
                           .init(5.4, 21.0, 0, r: 0.3), .init(7.6, 16.6, 0, r: 0.3), .init(6.6, 12.2, 0, r: 0.3)], .polished(0xCACBCC, rough: 0.12)),
                     .rod([.init(-4.1, 21.75, 0, r: 0.72), .init(0, 22.6, 0, r: 0.86), .init(4.1, 21.75, 0, r: 0.72)], accent.material)], pitch: 0.17)
    }

    static func casserole(_ main: Finish, _ accent: Finish) -> Prop {
        let coat = main.material
        func loop(_ side: Float) -> Part {
            .rod([.init(side * 11.3, 8.6, -3.3, r: 0.75), .init(side * 13.6, 8.9, -3.0, r: 0.62), .init(side * 14.9, 9.0, 0, r: 0.6),
                  .init(side * 13.6, 8.9, 3.0, r: 0.62), .init(side * 11.3, 8.6, 3.3, r: 0.75)], coat, flatness: 1.3)
        }
        return Prop([.turned([.flow(0, 0.2), .edge(9.6, 0, round: 1.4), .flow(11.6, 3.2), .edge(12.0, 10.4, round: 0.15), .edge(11.6, 10.4, round: 0.15), .flow(0, 10.2)], coat),
                     .turned([.flow(0, 10.5), .edge(12.2, 10.55, round: 0.16), .edge(12.2, 11.15, round: 0.2), .flow(9.4, 12.5), .flow(4.8, 13.5), .flow(0, 13.8)], coat),
                     .turned([.flow(0, 13.6), .edge(0.8, 13.7, round: 0.1), .flow(0.85, 14.4), .edge(2.1, 15.1, round: 0.25), .edge(2.1, 15.75, round: 0.3), .flow(0, 16.0)], accent.material),
                     loop(1), loop(-1)], pitch: 0.21)
    }

    static func pepperMill(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.05), .edge(2.9, 0, round: 0.25), .flow(3.05, 1.6), .flow(2.35, 6.6), .flow(1.95, 10.2), .edge(2.45, 14.7, round: 0.14), .flow(0, 14.7)], main.material),
              .turned([.flow(0, 14.75), .edge(2.1, 14.75, round: 0.03), .edge(2.1, 15.05, round: 0.03), .flow(0, 15.05)], accent.material),
              .turned([.flow(0, 15.1), .edge(2.45, 15.1, round: 0.14), .flow(2.75, 16.9), .flow(2.35, 19.3), .edge(0.8, 20.6, round: 0.3), .flow(0, 20.6)], main.material),
              .turned([.flow(0, 20.55), .edge(0.45, 20.6, round: 0.05), .flow(0.5, 20.9), .flow(0.98, 21.75), .flow(0.62, 22.55), .flow(0, 22.75)], accent.material)], pitch: 0.12)
    }

    static func canister(_ main: Finish, _ accent: Finish) -> Prop {
        Prop([.turned([.flow(0, 0.1), .edge(6.1, 0, round: 0.3), .edge(6.4, 0.6, round: 0.3), .flow(6.4, 8), .edge(6.4, 15.6, round: 0.18), .flow(0, 15.6)], main.material),
              .turned([.flow(0, 15.6), .edge(6.0, 15.65, round: 0.05), .edge(6.0, 16.0, round: 0.05), .flow(0, 16.0)], .enamel(0x151515, rough: 0.5)),
              .turned([.flow(0, 16.0), .edge(6.45, 16.02, round: 0.14), .edge(6.45, 18.0, round: 0.35), .flow(0, 18.05)], accent.material.grain(1, 0.05, 0.2))], pitch: 0.22)
    }
}
