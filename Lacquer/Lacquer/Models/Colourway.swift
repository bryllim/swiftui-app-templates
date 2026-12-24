/// The colour a record is pressed in, as light: how much red, green and blue is left after passing through it once.
struct Colourway: Sendable, Hashable, Codable {
    enum Pattern: String, Sendable, Hashable, Codable { case plain, marbled, halves }

    struct Tint: Sendable, Hashable, Codable {
        var red: Double, green: Double, blue: Double

        init(_ red: Double, _ green: Double, _ blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

        /// 1 has no colour at all, 0 is as strong as a colour can be.
        var greyness: Double { min(red, green, blue) / max(red, green, blue, 0.001) }

        /// How bright it looks, 0 to 1.
        var brightness: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
    }

    var name: String
    var tint: Tint
    var second: Tint?
    var pattern = Pattern.plain
    /// How much light the resin holds, 0 to 1. Clear resin holds very little.
    var body = 1.0
    var seed = 1

    static let cobalt = Colourway(name: "Cobalt", tint: Tint(0.012, 0.165, 0.62), seed: 3)
    static let oxblood = Colourway(name: "Oxblood", tint: Tint(0.42, 0.014, 0.024), seed: 4)
    static let amber = Colourway(name: "Amber", tint: Tint(0.86, 0.42, 0.035), seed: 5)
    static let moss = Colourway(name: "Moss", tint: Tint(0.15, 0.27, 0.05), seed: 6)
    static let smoke = Colourway(name: "Smoke", tint: Tint(0.20, 0.205, 0.225), body: 0.55, seed: 7)
    static let clear = Colourway(name: "Clear", tint: Tint(0.70, 0.77, 0.78), body: 0.16, seed: 8)
    static let marbled = Colourway(name: "Marbled plum", tint: Tint(0.20, 0.03, 0.16), second: Tint(0.80, 0.70, 0.74), pattern: .marbled, body: 0.6, seed: 12)
    static let confluence = Colourway(name: "Petrol and clear", tint: Tint(0.02, 0.20, 0.24), second: Tint(0.72, 0.80, 0.78), pattern: .halves, body: 0.6, seed: 10)
}
