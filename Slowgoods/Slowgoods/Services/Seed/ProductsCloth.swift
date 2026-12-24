import Foundation

extension Catalogue {
    static let cloth: [Product] = [
        Product(
            id: "hill", name: "Hill throw", kind: "Striped wool throw", form: .rolledThrow, category: .cloth, maker: Makers.marit,
            price: Money(major: 186),
            note: "Woven slowly and washed twice, which closes the weave and softens it.",
            material: "Lambswool, 130 × 180 cm, leather straps", care: "Air outdoors. Wash cool, dry flat.",
            size: Dimensions(width: 340, height: 160, depth: 160, weight: 1300), batch: 20,
            variants: [finish("charcoal", "Charcoal", .charcoal, .flax, stock: 4), finish("flax", "Flax", .flax, .charcoal, stock: 3),
                       finish("rust", "Rust", .rust, .flax, stock: 2)]),
        Product(
            id: "pudding", name: "Floor cushion", kind: "Round cushion, sixteen panels", form: .floorCushion, category: .cloth, maker: Makers.marit,
            price: Money(major: 92),
            note: "Filled with buckwheat hulls, which settle to your shape and hold it.",
            material: "Washed linen, buckwheat hulls", care: "The cover comes off. Wash at 30 °C.",
            size: Dimensions(width: 512, height: 144, depth: 512, weight: 2800), batch: 24,
            variants: [finish("flax", "Flax", .flax, .walnut, stock: 6), finish("charcoal", "Charcoal", .charcoal, .oak, stock: 5)])
    ]

    static let upkeep: [Product] = [
        Product(
            id: "suds", name: "Pot brush", kind: "Hand brush for pans", form: .potBrush, category: .upkeep, maker: Makers.benno,
            price: Money(major: 16, 50),
            note: "The knob fills the palm, so the work comes from the arm and not the wrist.",
            material: "Solid wood, tampico fibre", care: "Shake dry and stand it on its side.",
            size: Dimensions(width: 71, height: 104, depth: 71, weight: 120), batch: 120,
            variants: [finish("oak", "Oak", .oak, .oak, stock: 31), finish("walnut", "Walnut", .walnut, .walnut, stock: 26),
                       finish("black", "Black", .ebony, .ebony, stock: 18)]),
        Product(
            id: "soap", name: "Soap bottle", kind: "Refillable bottle with a pump", form: .soapBottle, category: .upkeep, maker: Makers.edda,
            price: Money(major: 42),
            note: "The pump unscrews and every part of it can be replaced.",
            material: "Mouth-blown glass, steel pump", care: "Rinse between refills. Holds 400 ml.",
            size: Dimensions(width: 80, height: 193, depth: 79, weight: 410), batch: 44,
            variants: [finish("amber", "Amber", .amber, .steel, stock: 12), finish("smoke", "Smoke", .smoke, .steel, stock: 9)]),
        Product(
            id: "rain", name: "Watering can", kind: "Two-litre can, long spout", form: .wateringCan, category: .upkeep, maker: Makers.wren,
            price: Money(major: 68),
            note: "The spout leaves low and ends high, so it reaches past the leaves to the soil.",
            material: "Metal body, brass rose", care: "Empty before a frost.",
            size: Dimensions(width: 384, height: 246, depth: 192, weight: 720), batch: 26,
            variants: [finish("steel", "Steel", .steel, .brass, stock: 7), finish("graphite", "Graphite", .graphite, .brass, stock: 5),
                       finish("bone", "Bone", .bone, .brass, stock: 3)])
    ]
}
