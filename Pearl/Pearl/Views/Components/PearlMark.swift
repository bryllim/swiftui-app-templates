import CoreGraphics
import Foundation
import SwiftUI

/// The pearl as a mark: on a line, in a row, in a calendar. Shaded point by point for the size it is
/// shown at, with a heavier rim and a harder edge of shadow than the large pearl, so its state still reads.
struct PearlMark: View {
    let light: PearlLight
    let size: CGFloat

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @State private var made: MarkKey?

    /// The same few marks come up again and again, so they are kept.
    private static var images: [MarkKey: CGImage] = [:]

    init(light: PearlLight, size: CGFloat) {
        self.light = light
        self.size = size
    }

    init(_ mood: PearlMood, size: CGFloat) { self.init(light: mood.light, size: size) }

    var body: some View {
        // Even sizes only, so a mark that grows does not ask for a new picture at every point.
        let key = MarkKey(light: light, side: Int((size * scale / 2).rounded(.up)) * 2, isDark: scheme == .dark)
        ZStack {
            if let image = Self.images[key] {
                Image(decorative: image, scale: scale).resizable().interpolation(.high)
            }
        }
        .frame(width: size, height: size)
        // Read so that the view draws again once its picture is ready.
        .opacity(made == key || Self.images[key] != nil ? 1 : 0)
        .animation(.easeOut(duration: 0.2), value: made)
        .task(id: key) {
            guard Self.images[key] == nil else { return }
            let image = await Task.detached(priority: .userInitiated) { MarkPicture(key: key).make() }.value
            Self.images[key] = image
            made = key
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct MarkKey: Hashable, Sendable {
    let light: PearlLight
    /// In pixels.
    let side: Int
    let isDark: Bool
}

/// Works out a small pearl one pixel at a time.
struct MarkPicture {
    let key: MarkKey

    func make() -> CGImage? {
        let side = key.side
        guard side > 0 else { return nil }
        let light = key.light
        let (toX, toY, toZ) = (light.direction.x, light.direction.y, light.direction.z)
        // Halfway between the light and the eye is where a lamp shows in the lacquer.
        let half = max((toX * toX + toY * toY + (toZ + 1) * (toZ + 1)).squareRoot(), 0.2)
        let gleam = min(max((toZ + 0.75) / 0.7, 0), 1) * light.key * (1 - light.alarm) * (light.film > 0 ? 1 : 0)
        let steps = 256
        let shade = PearlShade(light: light, isDark: key.isDark)
        let table = (0...steps).map { shade.channels(facing: crisp(Double($0) / Double(steps) * 2 - 1)) }
        let radius = Double(side) / 2
        // The rim is never thinner than a point and a half.
        // On white a dark ball needs a broader band of red before it reads as red at all.
        let rimWidth = min(max((key.isDark ? 4.5 : 4.5 + 5 * light.alarm) / radius, 0.12), key.isDark ? 0.4 : 0.55)

        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for row in 0..<side {
            let y = (Double(row) + 0.5) / radius - 1
            for column in 0..<side {
                let x = (Double(column) + 0.5) / radius - 1
                let out = (x * x + y * y).squareRoot()
                let cover = min(max((1 - out) * radius + 0.5, 0), 1)
                guard cover > 0 else { continue }
                let z = max(1 - out * out, 0).squareRoot()
                let facing = x * toX + y * toY + z * toZ
                var (red, green, blue) = table[Int(min(max((facing + 1) / 2, 0), 1) * Double(steps))]

                // Nacre turns rose to one side of the light and green to the other, most at the edge.
                let across = (x * -toY + y * toX) * out * light.film * (key.isDark ? 0.2 : 0.14)
                red *= 1 - max(-across, 0)
                green *= 1 - max(across, 0) * 0.8
                blue *= 1 - abs(across) * 0.2
                let turned = 1 - (key.isDark ? 0.4 : 0.22) * pow(out, 6)
                (red, green, blue) = (red * turned, green * turned, blue * turned)

                let (offX, offY) = (x - toX / half, y - toY / half)
                let spot = exp(-(offX * offX + offY * offY) / 0.045) * gleam * 0.9
                (red, green, blue) = (red + (1 - red) * spot, green + (1 - green) * spot, blue + (1 - blue) * spot)

                let edge = min(max((out - (1 - rimWidth)) / rimWidth, 0), 1)
                addRim(edge, x: x, y: y, to: &red, &green, &blue)

                let index = (row * side + column) * 4
                pixels[index] = byte(red * cover)
                pixels[index + 1] = byte(green * cover)
                pixels[index + 2] = byte(blue * cover)
                pixels[index + 3] = byte(cover)
            }
        }
        return PixelImage.colour(pixels, width: side, height: side)
    }

    /// Pulls the edge of shadow together, since a small ball has no room for a slow one.
    private func crisp(_ facing: Double) -> Double {
        let harder = facing + 0.16 * sin(.pi * min(max(facing, -1), 1))
        return min(max(harder, -1), 1)
    }

    /// Red all round when the money has run out, strongest on top, and otherwise a thread of light that
    /// keeps the dark side from vanishing into a dark room.
    private func addRim(_ edge: Double, x: Double, y: Double, to red: inout Double, _ green: inout Double, _ blue: inout Double) {
        let alarm = key.light.alarm
        let top = key.isDark ? 0.74 - 0.26 * y : 0.94 - 0.06 * y
        let strength = min(edge * 1.5, 1) * alarm * top
        red += ((key.isDark ? 1 : 0.86) - red) * strength
        green += (0.26 - green) * strength
        blue += (0.25 - blue) * strength
        guard key.isDark else { return }
        let thread = edge * edge * (0.16 + 0.12 * alarm * max(y, 0) * 2)
        (red, green, blue) = (min(red + thread, 1), min(green + thread, 1), min(blue + thread * 1.05, 1))
    }

    private func byte(_ value: Double) -> UInt8 { UInt8(min(max(value, 0), 1) * 255 + 0.5) }
}

#Preview("Marks") {
    VStack(spacing: 20) {
        ForEach([12, 18, 28, 44] as [CGFloat], id: \.self) { size in
            HStack(spacing: 20) { ForEach(PearlMood.allCases, id: \.self) { PearlMark($0, size: size) } }
        }
    }
    .padding()
    .background(Palette.ground)
}
