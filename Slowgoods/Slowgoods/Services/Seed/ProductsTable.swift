import Foundation

extension Catalogue {
    static let table: [Product] = [
        Product(
            id: "halm", name: "Shoulder vase", kind: "Tall vase with a narrow neck", form: .shoulderVase, category: .table, maker: Makers.odile,
            price: Money(major: 86),
            note: "Thrown in one piece. The neck is closed last, while the clay is still soft enough to move.",
            material: "Stoneware, fired to 1,240 °C", care: "Wash by hand. Watertight.",
            size: Dimensions(width: 155, height: 284, depth: 155, weight: 1150), batch: 24,
            variants: [finish("tenmoku", "Tenmoku", .tenmoku, .tenmoku, stock: 5), finish("chalk", "Chalk", .chalk, .chalk, stock: 3),
                       finish("ash", "Ash", .ash, .ash, stock: 0)]),
        Product(
            id: "pebble", name: "Moon jar", kind: "Round vase, made in two halves", form: .moonJar, category: .table, maker: Makers.tamas,
            price: Money(major: 138),
            note: "Two bowls joined at the rim. The seam stays slightly visible, and no two are perfectly round.",
            material: "Porcelain, clear glaze", care: "Rinse and air dry.",
            size: Dimensions(width: 265, height: 265, depth: 265, weight: 2100), batch: 18,
            variants: [finish("chalk", "Chalk", .chalk, .chalk, stock: 4), finish("celadon", "Celadon", .celadon, .celadon, stock: 3),
                       finish("iron", "Iron", .iron, .iron, stock: 2)]),
        Product(
            id: "morning", name: "Morning mug", kind: "Mug with a bare clay foot", form: .mug, category: .table, maker: Makers.odile,
            price: Money(major: 32),
            note: "The foot is left unglazed so it grips the table and stays cool to hold. It takes 350 ml.",
            material: "Stoneware", care: "Dishwasher and microwave safe.",
            size: Dimensions(width: 113, height: 92, depth: 86, weight: 380), batch: 60,
            variants: [finish("celadon", "Celadon", .celadon, .chalk, stock: 14), finish("chalk", "Chalk", .chalk, .chalk, stock: 9),
                       finish("tenmoku", "Tenmoku", .tenmoku, .chalk, stock: 1), finish("midnight", "Midnight", .midnight, .chalk, stock: 0)]),
        Product(
            id: "supper", name: "Supper bowl", kind: "Wide bowl on a small foot", form: .bowl, category: .table, maker: Makers.odile,
            price: Money(major: 44),
            note: "Bare clay outside, glazed inside. Deep enough for soup and wide enough for everything else.",
            material: "Stoneware", care: "Dishwasher safe.",
            size: Dimensions(width: 224, height: 90, depth: 224, weight: 690), batch: 48,
            variants: [finish("iron", "Iron, chalk", .iron, .chalk, stock: 8), finish("ash", "Ash, midnight", .ash, .midnight, stock: 12),
                       finish("rust", "Rust, celadon", .rust, .celadon, stock: 4)]),
        Product(
            id: "dairy", name: "Litre jug", kind: "Jug for water or milk", form: .jug, category: .table, maker: Makers.tamas,
            price: Money(major: 58),
            note: "The spout is pulled by hand and cut sharp underneath, so it stops without a drip.",
            material: "Stoneware", care: "Dishwasher safe. Holds one litre.",
            size: Dimensions(width: 158, height: 204, depth: 135, weight: 940), batch: 30,
            variants: [finish("chalk", "Chalk", .chalk, .chalk, stock: 6), finish("midnight", "Midnight", .midnight, .midnight, stock: 3)]),
        Product(
            id: "stack", name: "Plate set", kind: "Five plates in two sizes", form: .plates, category: .table, maker: Makers.tamas,
            price: Money(major: 128),
            note: "Three large and two small, fired together so the glazes match.",
            material: "Stoneware", care: "Dishwasher safe. Warm in a low oven.",
            size: Dimensions(width: 269, height: 69, depth: 269, weight: 3400), batch: 16,
            variants: [finish("midnight", "Midnight and chalk", .midnight, .chalk, stock: 3), finish("ash", "Ash and iron", .ash, .iron, stock: 2)]),
        Product(
            id: "patience", name: "Bail teapot", kind: "Teapot with an arched handle", form: .teapot, category: .table, maker: Makers.odile,
            price: Money(major: 142),
            note: "Four cups. The lid sits deep, so it stays in place to the last pour.",
            material: "Stoneware, steam-bent wood", care: "Rinse and air dry. Keep the handle out of the sink.",
            size: Dimensions(width: 224, height: 220, depth: 180, weight: 1080), batch: 12,
            variants: [finish("iron", "Iron", .iron, .oak, stock: 2), finish("chalk", "Chalk", .chalk, .walnut, stock: 1),
                       finish("celadon", "Celadon", .celadon, .oak, stock: 1)]),
        Product(
            id: "water", name: "Night carafe", kind: "Carafe with a wooden stopper", form: .carafe, category: .table, maker: Makers.edda,
            price: Money(major: 64),
            note: "Blown thick at the base, so it stands firm on a bedside table. Holds 700 ml.",
            material: "Mouth-blown glass, turned wood", care: "Wash the glass by hand. Wipe the stopper.",
            size: Dimensions(width: 115, height: 280, depth: 115, weight: 610), batch: 36,
            variants: [finish("smoke", "Smoke", .smoke, .walnut, stock: 10), finish("clear", "Clear", .clear, .oak, stock: 7)])
    ]
}
