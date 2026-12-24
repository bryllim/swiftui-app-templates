import simd

/// What a surface is made of. Colours are linear light, 0 to 1.
public struct Material: Sendable {
    enum Kind: Sendable {
        /// Unglazed clay: dry, sandy, faint throwing rings.
        case stoneware
        /// Clay under a glassy coat that pools in hollows and thins on edges.
        case glaze
        case brushed
        case polished
        case glass
        case wood
        /// Plain weave.
        case linen
        /// Raised, fuzzy wool.
        case wool
        case paper
        case wax
        /// Bundled fibres running outwards from the axis or down.
        case bristle
        case cork
        case sand
        case leather
        /// Flat baked enamel or paint.
        case enamel
    }

    var kind: Kind
    var colour: V3
    /// Speckle, late wood, the thread that crosses, or where a glaze breaks thin.
    var second: V3
    /// 0 is a mirror.
    var rough: Float
    /// Which way wood grain runs, in the part's own space.
    var axis = V3(0, 1, 0)
    /// How coarse the texture is. 1 is natural size.
    var scale: Float = 1
    /// Below this height the glaze stops and shows the clay it covers.
    var foot: (height: Float, clay: V3)?
    /// How much light passes through from a lamp inside.
    var glow: Float = 0
    /// How strongly it shines by itself in the dark, as a watch dial does.
    var lume: Float = 0

    init(_ kind: Kind, _ colour: V3, _ second: V3, rough: Float) {
        (self.kind, self.colour, self.second, self.rough) = (kind, colour, second, rough)
    }

    /// Hex colours as they should look on screen under neutral light.
    static func linear(_ hex: UInt32) -> V3 {
        func channel(_ shift: UInt32) -> Float {
            let c = Float((hex >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : powf((c + 0.055) / 1.055, 2.4)
        }
        return V3(channel(16), channel(8), channel(0))
    }

    public static func stoneware(_ hex: UInt32, speckle: UInt32) -> Material { Material(.stoneware, linear(hex), linear(speckle), rough: 0.62) }
    public static func glaze(_ hex: UInt32, breaking: UInt32, rough: Float = 0.045) -> Material { Material(.glaze, linear(hex), linear(breaking), rough: rough) }
    public static func enamel(_ hex: UInt32, rough: Float = 0.16) -> Material { Material(.enamel, linear(hex), linear(hex), rough: rough) }
    public static func brushed(_ hex: UInt32, rough: Float = 0.16) -> Material { Material(.brushed, linear(hex), linear(hex), rough: rough) }
    public static func polished(_ hex: UInt32, rough: Float = 0) -> Material { Material(.polished, linear(hex), linear(hex), rough: rough) }
    /// The colour is what a centimetre of glass lets through.
    public static func glass(_ hex: UInt32) -> Material { Material(.glass, linear(hex), linear(hex), rough: 0) }
    public static func wood(_ hex: UInt32, grain: UInt32, rough: Float = 0.36) -> Material { Material(.wood, linear(hex), linear(grain), rough: rough) }
    public static func linen(_ hex: UInt32, thread: UInt32, scale: Float = 1) -> Material {
        var material = Material(.linen, linear(hex), linear(thread), rough: 0.9)
        material.scale = scale
        return material
    }
    public static func wool(_ hex: UInt32, _ second: UInt32) -> Material { Material(.wool, linear(hex), linear(second), rough: 1) }
    public static func paper(_ hex: UInt32) -> Material { Material(.paper, linear(hex), linear(hex), rough: 0.8) }
    public static func wax(_ hex: UInt32) -> Material { Material(.wax, linear(hex), linear(hex), rough: 0.32) }
    public static func bristle(_ hex: UInt32, _ second: UInt32) -> Material { Material(.bristle, linear(hex), linear(second), rough: 0.6) }
    public static func cork(_ hex: UInt32, _ second: UInt32) -> Material { Material(.cork, linear(hex), linear(second), rough: 0.9) }
    public static func sand(_ hex: UInt32, _ second: UInt32) -> Material { Material(.sand, linear(hex), linear(second), rough: 0.9) }
    public static func leather(_ hex: UInt32) -> Material { Material(.leather, linear(hex), linear(hex), rough: 0.42) }

    /// Leaves the foot unglazed.
    public func bare(below height: Float, clay: UInt32) -> Material {
        var material = self
        material.foot = (height, Self.linear(clay))
        return material
    }

    public func grain(_ x: Float, _ y: Float, _ z: Float) -> Material {
        var material = self
        material.axis = unit(V3(x, y, z))
        return material
    }

    public func luminous(_ amount: Float) -> Material {
        var material = self
        material.lume = amount
        return material
    }

    public func glowing(_ amount: Float) -> Material {
        var material = self
        material.glow = amount
        return material
    }
}
