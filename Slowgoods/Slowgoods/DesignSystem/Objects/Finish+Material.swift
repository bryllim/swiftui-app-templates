import LatheStudio

extension Finish {
    /// What this finish is, as far as light is concerned.
    var material: Material {
        switch self {
        case .chalk: .glaze(0xEAE8E2, breaking: 0xF5F3EE)
        case .celadon: .glaze(0x93A698, breaking: 0xC6CDBC)
        case .midnight: .glaze(0x1B2836, breaking: 0x5B6870)
        case .tenmoku: .glaze(0x1E1512, breaking: 0x7C421F)
        case .ash: .stoneware(0xC4C0B8, speckle: 0x4E453B)
        case .iron: .stoneware(0x32302F, speckle: 0x121110)
        case .rust: .stoneware(0x9A5638, speckle: 0x3E2015)
        case .oak: .wood(0xCDA77A, grain: 0x8E6238)
        case .walnut: .wood(0x7A5337, grain: 0x34201A)
        case .ebony: .wood(0x34302E, grain: 0x141110, rough: 0.3)
        case .steel: .brushed(0xCACBCC)
        case .brass: .brushed(0xCFA862, rough: 0.13)
        case .smoke: .glass(0x3C3632)
        case .amber: .glass(0x8A3A04)
        case .clear: .glass(0xCDD8D3)
        case .flax: .linen(0xD3CABA, thread: 0xB3A792)
        case .charcoal: .linen(0x45454A, thread: 0x2B2B30)
        case .bone: .enamel(0xF1EDE4)
        case .graphite: .enamel(0x1A1B1D, rough: 0.12)
        case .paper: .paper(0xF2EBDD)
        }
    }

    /// The same finish as woven or felted cloth.
    func wool(_ stripe: Finish) -> Material {
        func yarn(_ finish: Finish) -> UInt32 {
            switch finish {
            case .charcoal: 0x3A3A40
            case .rust: 0x94492C
            case .midnight: 0x24303F
            default: 0xD6CDBD
            }
        }
        return .wool(yarn(self), yarn(stripe))
    }
}
