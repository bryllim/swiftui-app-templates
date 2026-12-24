import Pressroom
import SwiftUI

/// The record as a character, in any of its moods and at any size from an icon up.
struct RecordMascot: View {
    var mood: RecordMood
    var album: Album = Catalogue.mascot
    /// The width and height of the picture. The record is a little smaller, to leave room for the arm.
    var size: CGFloat

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Small records are drawn simply: at this size a machined arm would be a third of a pixel wide.
    private var isSmall: Bool { size < 72 }

    var body: some View {
        ZStack {
            if mood == .sleeved { sleeved } else { onDeck }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: On the deck

    private var geometry: DeckGeometry { DeckGeometry(centre: CGPoint(x: size * 0.45, y: size * 0.555), radius: size * 0.405) }

    private var onDeck: some View {
        let geometry = geometry, look = RecordLook(album), light = switch mood {
        case .finished: 0.16
        case .playing: 1.0
        case .warped: 0.5
        default: 0.80
        }
        return ZStack {
            RecordPool(look: look, radius: geometry.radius * (mood == .warped ? 0.97 : 1), strength: 0.25 + 0.75 * light)
                .position(x: geometry.centre.x + geometry.radius * (mood == .warped ? 0.10 : 0.07), y: geometry.centre.y + geometry.radius * (mood == .warped ? 0.15 : 0.09))
            TimelineView(.animation(paused: mood != .playing || reduceMotion)) { timeline in
                let angle = mood == .playing && !reduceMotion ? timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) * Speed.degreesPerSecond : resting
                RecordDisc(look: look, radius: geometry.radius, angle: angle, light: light, warp: mood == .warped ? 100 : 0, smear: mood == .turning ? 64 : 0)
            }
            .position(geometry.centre)
            arm(geometry)
        }
    }

    private var resting: Double {
        switch mood {
        case .turning: 38
        case .warped: -14
        case .finished: 12
        default: 0
        }
    }

    @ViewBuilder private func arm(_ geometry: DeckGeometry) -> some View {
        let angle = switch mood {
        case .playing: geometry.arm.angle(at: 0.72)
        case .turning: geometry.arm.angle(at: 0.86)
        default: geometry.arm.parked
        }
        if isSmall {
            let from = geometry.pivot, to = geometry.needle(angle)
            Path { path in
                path.move(to: from)
                path.addLine(to: to)
            }
            .stroke(palette.ink, style: StrokeStyle(lineWidth: max(size * 0.045, 1.3), lineCap: .round))
            .opacity(mood == .finished ? 0.4 : 0.9)
            .offset(y: mood == .turning ? -size * 0.03 : 0)
        } else {
            TonearmView(length: geometry.length, heading: geometry.heading(angle), lift: mood == .turning ? 1 : 0)
                .position(geometry.pivot)
        }
    }

    // MARK: In the sleeve

    private var sleeved: some View {
        let look = RecordLook(album), radius = size * 0.33
        return ZStack {
            // It stands on something: a shadow under the card, and colour where the record lets the light by.
            Ellipse().fill(.black.opacity(palette.isNight ? 0.8 : 0.20)).frame(width: size * 0.80, height: size * 0.035).blur(radius: size * 0.018)
                .position(x: size * 0.40, y: size * 0.855)
            StandingPool(look: look, radius: radius, reach: size * 0.20, view: .shelf, strength: 0.8)
                .position(x: size * 0.675, y: size * 0.51 + radius)
            RecordDisc(look: look, radius: radius, view: .shelf, angle: -32, light: 1, isLitFromRight: true)
                .overlay {
                    Rectangle().fill(.black.opacity(palette.isNight ? 0.7 : 0.35)).frame(width: size * 0.05, height: size * 0.72).blur(radius: size * 0.020)
                        .offset(x: size * 0.010)
                        .frame(width: radius * 2, height: radius * 2).clipShape(.circle)
                }
                .position(x: size * 0.675, y: size * 0.51)
            Sleeve(side: size * 0.70)
                .position(x: size * 0.345, y: size * 0.50)
        }
    }
}

/// A plain card sleeve, a little open where the record comes out.
struct Sleeve: View {
    var side: CGFloat

    @Environment(\.palette) private var palette

    var body: some View {
        let card = Color(white: palette.isNight ? 0.235 : 0.985), shade = Color(white: palette.isNight ? 0.085 : 0.80)
        ZStack {
            SleeveShape().fill(LinearGradient(colors: [card, card.mix(shade, 0.35), shade], startPoint: .topLeading, endPoint: .bottomTrailing))
            // The fold down the far edge and the light along the top.
            SleeveShape().stroke(LinearGradient(colors: [.white.opacity(palette.isNight ? 0.34 : 1), .white.opacity(0.02)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                 lineWidth: max(side * 0.004, 0.5))
            if side > 60 {
                Rectangle().fill(LinearGradient(colors: [.black.opacity(palette.isNight ? 0.35 : 0.10), .clear], startPoint: .leading, endPoint: .trailing))
                    .frame(width: side * 0.035).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: side, height: side)
    }
}

/// A square whose open side is cut in a shallow curve, for a thumb.
private struct SleeveShape: Shape {
    func path(in rect: CGRect) -> Path {
        let corner = rect.width * 0.008, bite = rect.height * 0.13
        return Path { path in
            path.move(to: CGPoint(x: rect.minX + corner, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY - bite))
            path.addCurve(to: CGPoint(x: rect.maxX, y: rect.midY + bite), control1: CGPoint(x: rect.maxX - bite * 0.75, y: rect.midY - bite * 0.72),
                          control2: CGPoint(x: rect.maxX - bite * 0.75, y: rect.midY + bite * 0.72))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + corner, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - corner), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + corner))
            path.addQuadCurve(to: CGPoint(x: rect.minX + corner, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        }
    }
}

#Preview("Moods") {
    LazyVGrid(columns: Array(repeating: GridItem(), count: 2), spacing: 20) {
        ForEach(RecordMood.allCases) { RecordMascot(mood: $0, size: 160) }
    }
    .lacquerPalette()
}
