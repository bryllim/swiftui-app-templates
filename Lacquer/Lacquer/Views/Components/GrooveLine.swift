import SwiftUI

/// The track as its groove, magnified: it swings wider where the music is louder. Drag along it to move the needle.
struct GrooveLine: View {
    /// Measured from the recording. Empty while that is not finished, and the groove is then a plain line.
    var loudness: [Float]
    var length: Double
    /// Seconds from the start.
    var position: Double
    var isAiming: Bool
    var aim: (Double) -> Void
    var drop: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    private var part: Double { length > 0 ? min(max(position / length, 0), 1) : 0 }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, x = width * part
            ZStack(alignment: .leading) {
                groove.stroke(palette.ink.opacity(0.30), style: Self.pen)
                groove.stroke(palette.ink, style: Self.pen).mask(alignment: .leading) { Rectangle().frame(width: x) }
                // The needle.
                Capsule().fill(palette.ink).frame(width: 2, height: isAiming ? 44 : 30).position(x: x, y: proxy.size.height / 2)
                    .animation(environment.motion(Motion.press), value: isAiming)
            }
            .animation(environment.motion(Motion.carry), value: loudness.isEmpty)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { aim(min(max($0.location.x / max(width, 1), 0), 1) * length) }
                .onEnded { _ in drop() })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Position in the track")
        .accessibilityValue("\(position.spokenTime) of \(length.spokenTime)")
        .accessibilityAdjustableAction { direction in
            aim(min(max(position + (direction == .increment ? 10 : -10), 0), length))
            drop()
        }
    }

    private static let pen = StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
    private var groove: GrooveShape { GrooveShape(loudness: loudness, depth: loudness.isEmpty ? 0 : 1) }
}

/// A groove goes from side to side once for each wave, and as far each time as the music is loud just there. Every swing
/// takes its size from its own moment in the recording, so quiet beginnings, breaks and endings can be seen.
struct GrooveShape: Shape {
    var loudness: [Float]
    /// 0 for a straight line, 1 for the whole swing.
    var depth: CGFloat

    /// Points from one side to the other.
    static let stride: CGFloat = 1.9

    nonisolated var animatableData: CGFloat {
        get { depth }
        set { depth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let swings = Self.swings(loudness, count: max(Int(rect.width / Self.stride), 2)), reach = rect.height * 0.46 * depth
        return Path { path in
            var last = CGPoint(x: 0, y: rect.midY)
            path.move(to: last)
            for (index, swing) in swings.enumerated() {
                let next = CGPoint(x: rect.width * CGFloat(index + 1) / CGFloat(swings.count + 1), y: rect.midY + (index.isMultiple(of: 2) ? -1 : 1) * swing * reach)
                // Level at each side, steep in between.
                let middle = (last.x + next.x) / 2
                path.addCurve(to: next, control1: CGPoint(x: middle, y: last.y), control2: CGPoint(x: middle, y: next.y))
                last = next
            }
            path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        }
    }

    /// How far each swing goes, 0 to 1.
    static func swings(_ loudness: [Float], count: Int) -> [CGFloat] {
        guard !loudness.isEmpty else { return Array(repeating: 0, count: count) }
        return (0..<count).map { index in
            let from = loudness.count * index / count, to = max(loudness.count * (index + 1) / count, from + 1)
            // Between a third and all of full loudness is where music spends its time, so that is spread over most of the height.
            let level = Double(loudness[from..<min(to, loudness.count)].max() ?? 0)
            return CGFloat(0.03 + 0.97 * pow(level, 1.6))
        }
    }
}

extension Double {
    /// Seconds as "3:07".
    var clockTime: String {
        let whole = Int(max(self, 0))
        return "\(whole / 60):\(whole % 60 < 10 ? "0" : "")\(whole % 60)"
    }

    /// Seconds as "3 minutes, 7 seconds".
    var spokenTime: String { Duration.seconds(Int(max(self, 0))).formatted(.units(allowed: [.minutes, .seconds], width: .wide)) }
}
