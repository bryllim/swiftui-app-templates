import SkyEngine
import SwiftUI

/// The sun's way over the day and the moon's, above one horizon, with both where they are now.
struct SunPath: View {
    var almanac: Almanac
    var remarks: Remarks

    @State private var moon: CGImage?
    private static let tall: CGFloat = 150, side: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GeometryReader { geometry in
                let size = geometry.size, sun = almanac.sunPath.map { at($0, size) }, moonAt = almanac.moonPath.map { at($0, size) }, horizon = y(0)
                ZStack(alignment: .topLeading) {
                    // Under the horizon both lines are only a trace.
                    Curve(points: moonAt).stroke(style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 5])).opacity(0.75).mask(alignment: .top) { over(horizon) }
                    Curve(points: sun).stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round)).mask(alignment: .top) { over(horizon) }
                    Curve(points: sun, floor: horizon).fill(LinearGradient(colors: [Ink.light.opacity(0.13), .clear], startPoint: .top, endPoint: .bottom)).mask(alignment: .top) { over(horizon, trace: 0) }
                    Rectangle().frame(height: 1).opacity(0.34).offset(y: horizon)
                    if let moon, let place = now(almanac.moonPath, size) {
                        Image(decorative: moon, scale: 1).resizable().frame(width: Self.side, height: Self.side).position(place).opacity(place.y < horizon ? 1 : 0.35)
                    }
                    if let place = now(almanac.sunPath, size) {
                        let isUp = place.y < horizon
                        Circle().fill(RadialGradient(colors: [Ink.light.opacity(isUp ? 0.5 : 0.12), .clear], center: .center, startRadius: 4, endRadius: 30)).frame(width: 60, height: 60).position(place)
                        Circle().fill(isUp ? Ink.light : Ink.deep).stroke(Ink.light.opacity(isUp ? 1 : 0.6), lineWidth: 1.5).frame(width: 13, height: 13).position(place)
                    }
                }
            }
            .frame(height: Self.tall)
            // Cut off only at the foot, where the night runs on down. The sun's glow may spill over the other sides.
            .mask { Rectangle().padding([.top, .horizontal], -34) }
            VStack(alignment: .leading, spacing: 3) {
                if let rise = almanac.sun.rise, let set = almanac.sun.set {
                    Text("Up at \(remarks.wording.clock(rise)), down at \(remarks.wording.clock(set))").monospacedDigit()
                }
                Text(Remarks.moon(almanac.moonPhase))
            }
            .typeStyle(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(Ink.quiet)
        }
        .task(id: (almanac.moonPhase * 60).rounded()) {
            let phase = Float(almanac.moonPhase)
            moon = await Task.detached { Pictures.moon(side: 72, phase: phase) }.value
        }
        .accessibilityElement(children: .combine)
    }

    /// Everything above the horizon, and a trace of what is under it.
    private func over(_ horizon: CGFloat, trace: Double = 0.25) -> some View {
        VStack(spacing: 0) {
            Color.black.frame(height: horizon)
            Color.black.opacity(trace)
        }
    }

    private func y(_ degrees: Double) -> CGFloat { Self.tall * CGFloat(0.70 - 0.66 * degrees / 90) }

    private func at(_ height: Almanac.Height, _ size: CGSize) -> CGPoint {
        guard let first = almanac.sunPath.first?.date, let last = almanac.sunPath.last?.date, last > first else { return .zero }
        return CGPoint(x: size.width * height.date.timeIntervalSince(first) / last.timeIntervalSince(first), y: y(height.degrees))
    }

    private func now(_ path: [Almanac.Height], _ size: CGSize) -> CGPoint? {
        guard let next = path.firstIndex(where: { $0.date > almanac.date }), next > 0 else { return nil }
        let a = path[next - 1], b = path[next], t = almanac.date.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
        return at(.init(date: almanac.date, degrees: a.degrees + (b.degrees - a.degrees) * t), size)
    }
}
