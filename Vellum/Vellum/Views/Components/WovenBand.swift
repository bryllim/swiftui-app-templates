import SwiftUI

/// A month as a woven band of light. Six threads run the length of it, one for each mood, crossing over and
/// under one another. On the days a mood was written in, its thread opens out and is lit.
struct WovenBand: View, Equatable {
    let weave: Weave
    /// From the sides of the band to its first and last day.
    let margin: CGFloat
    @Environment(\.colorScheme) private var scheme

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.weave == rhs.weave && lhs.margin == rhs.margin }

    var body: some View {
        // Drawn once for each month. Nothing here depends on time or on a finger.
        Canvas { context, size in
            let isDark = scheme == .dark
            let loom = Loom(weave: weave, size: size, margin: margin)
            for part in [0.0, 1.0] {
                for thread in weave.threads.indices {
                    let light = isDark ? MoodLight.dark(weave.threads[thread].mood) : MoodLight.light(weave.threads[thread].mood)
                    if part == 0 { glow(thread, loom, light, isDark, context) } else { silk(thread, loom, light, isDark, context) }
                }
            }
        }
        .mask { BandEnds() }
    }

    /// The light a thread gives off around itself.
    private func glow(_ thread: Int, _ loom: Loom, _ light: MoodLight, _ isDark: Bool, _ context: GraphicsContext) {
        var soft = context
        soft.addFilter(.blur(radius: 20))
        soft.opacity = isDark ? 0.75 : 0.62
        soft.fill(loom.ribbon(thread, spread: 1.25), with: loom.shading(thread, light.beside.color, base: 0, most: 0.85))
    }

    /// The thread: a sheer body, the filaments it's spun from, and light along its upper edge.
    private func silk(_ thread: Int, _ loom: Loom, _ light: MoodLight, _ isDark: Bool, _ context: GraphicsContext) {
        context.fill(loom.ribbon(thread, spread: 1), with: loom.shading(thread, light.near.color, base: isDark ? 0.16 : 0.14, most: isDark ? 0.50 : 0.46))
        let filaments = 13
        for filament in 0..<filaments {
            let across = Double(filament) / Double(filaments - 1) * 2 - 1
            let isEdge = filament == 0
            let color = isEdge ? (isDark ? light.horizon.color : .white) : light.near.color
            context.stroke(
                loom.line(thread, across: across),
                with: loom.shading(thread, color, base: isEdge ? 0.55 : 0.10, most: isEdge ? 0.95 : 0.55 - abs(across) * 0.18),
                lineWidth: isEdge ? 1.2 : 0.7
            )
        }
    }
}

/// The band before the month is known: outlines of the same six threads, winding just as they will when they light.
struct WaitingBand: View {
    let dayCount: Int
    let margin: CGFloat
    @Shades private var shades

    var body: some View {
        let shades = shades
        return Canvas { context, size in
            let loom = Loom(weave: Weave(restingFor: dayCount), size: size, margin: margin)
            for thread in loom.weave.threads.indices {
                let ribbon = loom.ribbon(thread, spread: 1)
                context.fill(ribbon, with: .color(shades.hairline.opacity(0.22)))
                context.stroke(ribbon, with: .color(shades.hairline), lineWidth: 1)
            }
        }
        .mask { BandEnds() }
        .modifier(Pulse())
    }
}

/// The threads come out of nothing at one side and go back into it at the other.
private struct BandEnds: View {
    var body: some View {
        LinearGradient(
            stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08), .init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
            startPoint: .leading, endPoint: .trailing
        )
    }
}

/// Where everything in the band goes.
struct Loom {
    let weave: Weave
    let size: CGSize
    let margin: CGFloat

    private static let steps = 5

    func x(of day: Double) -> CGFloat {
        margin + CGFloat(day / Double(max(1, weave.dayCount - 1))) * (size.width - margin * 2)
    }

    /// The day under a point, counting from 0.
    func day(at x: CGFloat) -> Int {
        let share = (x - margin) / max(1, size.width - margin * 2)
        return min(weave.dayCount - 1, max(0, Int((share * CGFloat(weave.dayCount - 1)).rounded())))
    }

    /// The middle of a thread and half its width. Every thread winds from one side of the band to the other at its
    /// own slow pace, and that is what makes them cross. Light only ever changes the width, so the winding stays
    /// smooth however the days fall.
    func place(_ thread: Int, day: Double) -> (y: CGFloat, half: CGFloat) {
        let light = weave.threads[thread].light(at: day), index = Double(thread), room = size.height / 2
        let wind = sin(day * (0.235 + index * 0.017) + index * 2 * .pi / 6) * 0.44 + sin(day * 0.11 + index * 2.4) * 0.14
        return (room + room * wind, 1.6 + room * 0.25 * light)
    }

    private var days: [Double] {
        (-Self.steps * 2...(weave.dayCount + 1) * Self.steps).map { Double($0) / Double(Self.steps) }
    }

    func line(_ thread: Int, across: Double) -> Path {
        var path = Path()
        for (index, day) in days.enumerated() {
            let place = place(thread, day: day)
            // The filaments slide over one another along the thread, so it looks twisted rather than ruled.
            let twist = across + 0.22 * sin(day * 0.45 + across * 2.2 + Double(thread)) * (1 - across * across)
            let point = CGPoint(x: x(of: day), y: place.y + place.half * twist)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }

    func ribbon(_ thread: Int, spread: Double) -> Path {
        let places = days.map { (x: x(of: $0), place: place(thread, day: $0)) }
        var path = Path()
        path.addLines(places.map { CGPoint(x: $0.x, y: $0.place.y - $0.place.half * spread) } + places.reversed().map { CGPoint(x: $0.x, y: $0.place.y + $0.place.half * spread) })
        path.closeSubpath()
        return path
    }

    /// Brighter where the thread is lit.
    func shading(_ thread: Int, _ color: Color, base: Double, most: Double) -> GraphicsContext.Shading {
        let count = weave.dayCount * 2
        let stops = (0...count).map { step in
            let light = weave.threads[thread].light(at: Double(step) / 2)
            return Gradient.Stop(color: color.opacity(base + (most - base) * light), location: x(of: Double(step) / 2) / size.width)
        }
        return .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
    }
}
