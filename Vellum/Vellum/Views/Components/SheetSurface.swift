import SwiftUI

/// A sheet of vellum: a veil thin enough for the light, and the sheet beneath, to come through.
struct SheetSurface: View {
    /// The mood the sheet has kept, as a stain of light low on its trailing side. Nil for a blank sheet.
    var mood: Mood?
    var corner: CGFloat = 34
    /// The light it was just kept with, still in it.
    var isFresh = false

    @Shades private var shades
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            SheetShadow(corner: corner)
            shape.fill(LinearGradient(colors: [shades.veilTop, shades.veilBottom], startPoint: .top, endPoint: .bottom))
            if let mood {
                stain(mood).clipShape(shape)
                stain(mood).clipShape(shape).opacity(isFresh ? 1 : 0)
            }
            shape.strokeBorder(
                LinearGradient(
                    stops: [
                        .init(color: shades.edge, location: 0), .init(color: shades.edge.opacity(0.35), location: 0.12),
                        .init(color: shades.edge.opacity(0.22), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom
                ), lineWidth: 1
            )
        }
        .accessibilityHidden(true)
    }

    private func stain(_ mood: Mood) -> some View {
        let light = scheme == .dark ? MoodLight.dark(mood) : MoodLight.light(mood)
        let strength = scheme == .dark ? 0.46 : 0.50
        return GeometryReader { proxy in
            ZStack {
                glow(light.beside, strength * 0.55, center: UnitPoint(x: 0.52, y: 0.62), reach: proxy.size.width * 0.75)
                glow(light.near, strength, center: UnitPoint(x: 1.02, y: 0.40), reach: proxy.size.width * 0.72)
            }
        }
    }

    private func glow(_ tone: Tone, _ strength: Double, center: UnitPoint, reach: CGFloat) -> some View {
        RadialGradient(
            stops: (0...12).map { step in
                let distance = Double(step) / 12
                return .init(color: tone.color.opacity(strength * exp(-distance * distance * 3.6) * (1 - distance)), location: distance)
            },
            center: center, startRadius: 0, endRadius: reach
        )
    }
}

/// The soft dark a sheet leaves on whatever is under it. It's kept strictly outside the sheet, because a
/// shadow seen through vellum would look like dirt.
///
/// Drawn once and stretched, so a stack of moving sheets costs no blurs.
private struct SheetShadow: View {
    let corner: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static let spread: CGFloat = 30
    private static let scale: CGFloat = 2

    var body: some View {
        if let image = Self.image(corner: corner) {
            let inset = Self.spread + corner * 1.6
            Image(decorative: image, scale: Self.scale)
                .resizable(capInsets: EdgeInsets(top: inset, leading: inset, bottom: inset, trailing: inset))
                .padding(-Self.spread)
                .opacity(scheme == .dark ? 0.75 : 0.17)
        }
    }

    @MainActor private static var drawn: [CGFloat: CGImage] = [:]

    @MainActor private static func image(corner: CGFloat) -> CGImage? {
        if let image = drawn[corner] { return image }
        let side = (spread + corner * 1.6) * 2 + 8
        let pixels = Int(side * scale)
        guard let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        let whole = CGRect(x: 0, y: 0, width: side, height: side)
        let sheet = Path(roundedRect: whole.insetBy(dx: spread, dy: spread), cornerRadius: corner, style: .continuous).cgPath
        context.addRect(whole)
        context.addPath(sheet)
        context.clip(using: .evenOdd)
        let dark = CGColor(srgbRed: 0.10, green: 0.11, blue: 0.20, alpha: 1)
        context.setShadow(offset: .zero, blur: spread * scale * 0.9, color: dark)
        context.setFillColor(dark)
        context.addPath(sheet)
        context.fillPath()
        drawn[corner] = context.makeImage()
        return drawn[corner]
    }
}
