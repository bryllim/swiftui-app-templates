import Foundation

/// Which object this is. The model only names the form; how it is made belongs to `DesignSystem/Objects`.
enum ObjectForm: String, Codable, Sendable, CaseIterable {
    case shoulderVase, moonJar, mug, bowl, jug, plates, teapot, carafe
    case kettle, casserole, pepperMill, canister
    case domeLamp, linenLamp, candlesticks, paperLantern
    case stool, clock, hourglass
    case floorCushion, rolledThrow
    case potBrush, soapBottle, wateringCan
}

/// Every finish the shop sells.
enum Finish: String, Codable, Sendable, CaseIterable {
    /// Glazes.
    case chalk, celadon, midnight, tenmoku
    /// Bare stoneware.
    case ash, iron, rust
    case oak, walnut, ebony
    case steel, brass
    case smoke, amber, clear
    /// Cloth and paper.
    case flax, charcoal, paper
    /// Enamel.
    case bone, graphite
}

/// Two finishes are enough to describe any object in the catalogue:
/// the body, and whatever plays against it (lid, handle, lining, base).
struct Colourway: Codable, Sendable, Hashable {
    var main: Finish
    var accent: Finish
}

extension Finish {
    var name: String {
        switch self {
        case .chalk: "Chalk"
        case .celadon: "Celadon"
        case .midnight: "Midnight"
        case .tenmoku: "Tenmoku"
        case .ash: "Ash"
        case .iron: "Iron"
        case .rust: "Rust"
        case .oak: "Oak"
        case .walnut: "Walnut"
        case .ebony: "Black"
        case .steel: "Steel"
        case .brass: "Brass"
        case .smoke: "Smoke"
        case .amber: "Amber"
        case .clear: "Clear"
        case .flax: "Flax"
        case .charcoal: "Charcoal"
        case .paper: "Paper"
        case .bone: "Bone"
        case .graphite: "Graphite"
        }
    }
}
