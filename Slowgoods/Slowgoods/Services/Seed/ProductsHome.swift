import Foundation

extension Catalogue {
    static let kitchen: [Product] = [
        Product(
            id: "boil", name: "Pour kettle", kind: "Kettle with a narrow spout", form: .kettle, category: .kitchen, maker: Makers.wren,
            price: Money(major: 164),
            note: "Spun from one sheet of steel. The narrow spout pours a slow, even line.",
            material: "Brushed steel, turned wood", care: "Any hob. Wipe dry to keep the finish.",
            size: Dimensions(width: 243, height: 235, depth: 186, weight: 980), batch: 28,
            variants: [finish("walnut", "Walnut", .steel, .walnut, stock: 9), finish("oak", "Oak", .steel, .oak, stock: 4),
                       finish("black", "Graphite", .graphite, .ebony, stock: 3)]),
        Product(
            id: "sunday", name: "Sunday pot", kind: "Four-litre pot with a lid", form: .casserole, category: .kitchen, maker: Makers.wren,
            price: Money(major: 118),
            note: "Heavy enough to hold its heat at the table. The lid fits close and keeps the steam in.",
            material: "Enamel on cast iron, metal knob", care: "Any hob, oven to 230 °C. Let it cool before washing.",
            size: Dimensions(width: 310, height: 160, depth: 244, weight: 4200), batch: 20,
            variants: [finish("graphite", "Graphite", .graphite, .brass, stock: 4), finish("bone", "Bone, steel knob", .bone, .steel, stock: 5),
                       finish("brass", "Bone, brass knob", .bone, .brass, stock: 0)]),
        Product(
            id: "grind", name: "Turned mill", kind: "Pepper mill", form: .pepperMill, category: .kitchen, maker: Makers.ivo,
            price: Money(major: 64),
            note: "Body and head are cut from the same length of wood, so the grain runs straight through.",
            material: "Solid wood, ceramic mechanism", care: "Wipe with a dry cloth. Oil once a year.",
            size: Dimensions(width: 61, height: 228, depth: 61, weight: 340), batch: 50,
            variants: [finish("walnut", "Walnut", .walnut, .steel, stock: 13), finish("oak", "Oak", .oak, .brass, stock: 8),
                       finish("black", "Black", .ebony, .steel, stock: 5)]),
        Product(
            id: "larder", name: "Larder tin", kind: "Airtight tin, 1.6 litres", form: .canister, category: .kitchen, maker: Makers.wren,
            price: Money(major: 38),
            note: "The lid is solid wood on a rubber ring. It closes slowly, because the air has to leave.",
            material: "Brushed steel, solid wood", care: "Wash the tin by hand. Wipe the lid.",
            size: Dimensions(width: 129, height: 180, depth: 129, weight: 520), batch: 80,
            variants: [finish("oak", "Steel and oak", .steel, .oak, stock: 22), finish("walnut", "Brass and walnut", .brass, .walnut, stock: 17),
                       finish("bone", "Bone and oak", .bone, .oak, stock: 6)])
    ]

    static let light: [Product] = [
        Product(
            id: "toadstool", name: "Dome lamp", kind: "Table lamp with an opal shade", form: .domeLamp, category: .light, maker: Makers.sunniva,
            price: Money(major: 245),
            note: "The shade is blown in two layers, clear over white, so the light has no visible source.",
            material: "Opal glass, metal base", care: "Dust with a dry cloth. One E27 bulb, up to 8 W.",
            size: Dimensions(width: 298, height: 353, depth: 298, weight: 2400), batch: 14,
            variants: [finish("brass", "Brass", .chalk, .brass, stock: 3), finish("steel", "Steel", .chalk, .steel, stock: 2),
                       finish("graphite", "Graphite", .chalk, .graphite, stock: 1)]),
        Product(
            id: "evening", name: "Linen lamp", kind: "Stoneware lamp, linen shade", form: .linenLamp, category: .light, maker: Makers.sunniva,
            price: Money(major: 210),
            note: "The linen is left unbleached. It warms the light more than a white shade does.",
            material: "Stoneware, linen, brass", care: "Brush the shade gently. One E27 bulb, up to 8 W.",
            size: Dimensions(width: 263, height: 404, depth: 263, weight: 2200), batch: 10,
            variants: [finish("ash", "Ash", .flax, .ash, stock: 2), finish("iron", "Iron", .flax, .iron, stock: 2)]),
        Product(
            id: "pair", name: "Candle pair", kind: "Two candlesticks", form: .candlesticks, category: .light, maker: Makers.wren,
            price: Money(major: 72),
            note: "One tall, one short, turned from the same rod.",
            material: "Solid metal, two candles included", care: "Polish with a soft cloth, or let it darken.",
            size: Dimensions(width: 172, height: 300, depth: 104, weight: 840), batch: 26,
            variants: [finish("brass", "Brass", .brass, .brass, stock: 8), finish("steel", "Steel", .steel, .steel, stock: 5)]),
        Product(
            id: "moon", name: "Paper lantern", kind: "Floor light on three legs", form: .paperLantern, category: .light, maker: Makers.sunniva,
            price: Money(major: 96),
            note: "Mulberry paper over a single coil of wire. It folds flat.",
            material: "Mulberry paper, steel wire", care: "Dust with a dry brush.",
            size: Dimensions(width: 320, height: 336, depth: 320, weight: 520), batch: 30,
            variants: [finish("walnut", "Walnut", .paper, .walnut, stock: 9), finish("steel", "Steel", .paper, .steel, stock: 4)])
    ]

    static let room: [Product] = [
        Product(
            id: "milking", name: "Milking stool", kind: "Three-legged stool", form: .stool, category: .room, maker: Makers.pascoe,
            price: Money(major: 168),
            note: "Three legs stand steady on any floor. The seat is hollowed by hand.",
            material: "Solid wood, wedged joints", care: "Wipe clean. Holds 120 kg.",
            size: Dimensions(width: 328, height: 438, depth: 328, weight: 3100), batch: 18,
            variants: [finish("oak", "Oak", .oak, .oak, stock: 4), finish("walnut", "Walnut", .walnut, .walnut, stock: 3),
                       finish("black", "Black", .ebony, .ebony, stock: 2)]),
        Product(
            id: "roughly", name: "Hour clock", kind: "Clock with one hand", form: .clock, category: .room, maker: Makers.wren,
            price: Money(major: 134),
            note: "One hand, read against twelve marks. It is accurate to about five minutes by eye.",
            material: "Metal case, enamelled face", care: "One AA battery, about two years.",
            size: Dimensions(width: 224, height: 232, depth: 58, weight: 890), batch: 22,
            variants: [finish("steel", "Steel", .steel, .bone, stock: 6), finish("brass", "Brass", .brass, .bone, stock: 4),
                       finish("graphite", "Graphite", .graphite, .bone, stock: 0)]),
        Product(
            id: "hour", name: "Hourglass", kind: "Fifteen minutes of sand", form: .hourglass, category: .room, maker: Makers.edda,
            price: Money(major: 78),
            note: "Blown as one tube and pinched at the middle. Each is timed, then sealed.",
            material: "Glass, solid wood, brass, river sand", care: "Dust with a soft cloth.",
            size: Dimensions(width: 106, height: 208, depth: 106, weight: 430), batch: 15,
            variants: [finish("walnut", "Walnut", .walnut, .brass, stock: 3), finish("oak", "Oak", .oak, .brass, stock: 1)])
    ]
}
