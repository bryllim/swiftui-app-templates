import Relief
import SwiftUI

/// How much room the words on the main screen need at the current text size.
struct StageText: Hashable {
    /// The two lines at the top.
    var header: CGFloat = 45
    /// The line under the time.
    var line: CGFloat = 44
    /// The row at the foot.
    var foot: CGFloat = 60
    /// How far across the screen the top lines reach.
    var headerReach: CGFloat = 136
}

/// Where everything on the main screen goes. The sand, the masks over it and the words under the
/// stone all read their places from here, so they cannot drift apart.
struct StageLayout: Hashable {
    var size: CGSize
    var safeTop: CGFloat
    var safeBottom: CGFloat
    var text = StageText()

    /// Clear of the top lines, and of the line under the time.
    private var top: CGFloat { safeTop + 8 + text.header }
    private var bottom: CGFloat { size.height - safeBottom - 10 - text.foot - text.line }

    /// The time fills the width the margins leave, and gives way on a short screen or to large text.
    var timeSize: CGFloat { min(size.width * 0.47, size.height * 0.215, max(bottom - top, 0) * 0.33) }

    /// Half the height of the figures, which are shorter than the size of their type.
    var timeReach: CGFloat { timeSize * 0.36 }

    /// The middle of the figures.
    var timeCentre: CGFloat { min(safeTop + (size.height - safeTop - safeBottom) * 0.724, bottom - timeReach - 8) }

    /// The middle of the stone.
    var centre: CGPoint {
        let usual = safeTop + (size.height - safeTop - safeBottom) * 0.352
        // Top lines that reach the middle leave less room above the stone, so it lies between them and the time.
        let between = (top + timeCentre - timeReach) / 2
        return CGPoint(x: size.width / 2, y: text.headerReach > size.width * 0.45 ? max(usual, between) : usual)
    }

    var stone: CGFloat { min(size.width * 0.151, size.height * 0.075, reach * 0.31) }

    /// How far from the middle of the stone a ring may go. Rings may run off the sides of the screen, but
    /// never behind the time or the lines at the top.
    var reach: CGFloat {
        let below = timeCentre - timeReach - centre.y
        let above = hypot(max(centre.x - text.headerReach, 0), centre.y - top)
        return min(below, above) - 9
    }

    /// From one groove to the next, for a session of a given length. Up to 25 minutes a wide rake is used.
    /// A longer one fills the same circle with finer grooves. It changes every five minutes and not every one,
    /// so the sand is raked afresh only now and then while the length is being set.
    func spacing(forMinutes minutes: Int) -> CGFloat {
        (reach - stone - SandScene.Plot.margin) / CGFloat(Self.ringsShown(forMinutes: minutes))
    }

    static func ringsShown(forMinutes minutes: Int) -> Int { max((minutes + 4) / 5 * 5, 25) }
}

/// The pictures the main screen is made of. Each shows the same sand, stone and light, so any part of
/// one can be laid over any other.
struct SandScenes: Hashable {
    static let bearing = -52.0

    var layout: StageLayout
    var pebble: Pebble
    var isDark: Bool
    var scale: CGFloat
    /// How long the session is, which decides how fine the rake is.
    var minutes: Int

    var outline: Outline { pebble.outline(radius: layout.stone) }
    var spacing: CGFloat { layout.spacing(forMinutes: minutes) }
    private var rings: Int { StageLayout.ringsShown(forMinutes: minutes) }

    /// How far from the stone's edge a number of rings reaches.
    func distance(ofRing ring: Double) -> CGFloat { SandScene.Plot.margin + CGFloat(ring) * spacing }

    /// Before the rake.
    var smooth: Picture { .sand(scene(rings: 0)) }
    /// Every ring there is room for. Masks decide how many are seen.
    var raked: Picture { .sand(scene(rings: rings)) }
    /// The same rings with the moon full on them. On pale sand it comes in lower, because there the light can
    /// only be told from the sand by the dark groove it leaves beside it.
    var lit: Picture {
        .sand(scene(rings: rings, light: .init(bearing: Self.bearing, height: isDark ? 48 : 24, strength: isDark ? 11 : 1.15, cold: 1), reach: 1_400))
    }
    /// Left alone for a while.
    var rippled: Picture { .sand(scene(rings: 0, surface: .rippled)) }
    var crumble: Picture { .crumble(layout.size) }
    /// Without the stone's shadow, for when the stone has been put away.
    var bare: Picture {
        var scene = scene(rings: 0)
        scene.plots = []
        return .sand(scene)
    }

    private func scene(rings: Int, surface: SandScene.Surface = .smooth,
                       light: SandScene.Light = .init(bearing: bearing, height: 22, strength: 1), reach: CGFloat = 520) -> SandScene {
        SandScene(size: layout.size, scale: scale, isDark: isDark,
                  // Smooth sand is the same however fine the rake is.
                  plots: [.init(centre: layout.centre, outline: outline, rings: rings, spacing: rings == 0 ? 1 : spacing, isFrayed: false)],
                  surface: surface, light: light,
                  pool: CGPoint(x: 0.42, y: (layout.centre.y - 20) / max(layout.size.height, 1)), reach: reach)
    }
}

/// One ring round the stone, as a closed line that starts at the top and runs clockwise. The distance
/// can be animated, which is how sand is smoothed over and raked again.
struct Ring: Shape {
    var outline: Outline
    var centre: CGPoint
    var distance: CGFloat

    var animatableData: CGFloat {
        get { distance }
        set { distance = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(outline.ring(at: distance, centre: centre).points)
        path.closeSubpath()
        return path
    }
}
