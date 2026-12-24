import CoreGraphics
import Foundation
import Observation
import SkyEngine

/// Keeps the window's picture up to date. Asked for a new moment at every step of a drag, it prints one at a time in
/// the background and always goes on to the newest, so a slow phone shows fewer steps instead of falling behind.
@MainActor
@Observable
final class SkyConductor {
    private(set) var frame: SkyFrame?

    let studio: SkyStudio
    @ObservationIgnored private var wanted: (moment: SkyMoment, window: CGSize, drop: CGFloat)?
    @ObservationIgnored private var isPrinting = false
    @ObservationIgnored private var rest: Task<Void, Never>?

    init(studio: SkyStudio) { self.studio = studio }

    /// `drop` is how much lower than usual the cloud hangs, in shares of the window's height.
    func show(_ moment: SkyMoment, window: CGSize, drop: CGFloat = 0) {
        guard window.width > 0, wanted?.moment != moment || wanted?.window != window || wanted?.drop != drop else { return }
        wanted = (moment, window, drop)
        rest?.cancel()
        rest = Task {
            // Once nothing has changed for a moment, the second picture that the drift needs is worth printing.
            try? await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled { await print(resting: true) }
        }
        guard !isPrinting else { return }
        Task { await print(resting: false) }
    }

    /// Prints until the newest request has been met.
    private func print(resting: Bool) async {
        guard !isPrinting else { return }
        isPrinting = true
        defer { isPrinting = false }
        while let next = wanted {
            let made = await studio.frame(next.moment, window: next.window, drop: next.drop, resting: resting)
            frame = made
            if wanted?.moment == next.moment, wanted?.window == next.window, wanted?.drop == next.drop { return }
        }
    }

    /// Prints again whenever a finished cloud replaces a sketch.
    func follow() async {
        for await kind in await studio.arrivals() where wanted?.moment.clouds.contains(where: { $0.kind == kind }) == true { await print(resting: true) }
    }

    func prepare(_ kinds: [CloudKind]) { Task { await studio.prepare(kinds) } }
    func trim() { Task { await studio.trim() } }
}
