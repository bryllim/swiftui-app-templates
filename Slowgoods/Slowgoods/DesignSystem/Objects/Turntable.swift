import LatheStudio
import Observation
import SwiftUI

/// Turns one object under a finger. Pictures are taken one after another while it moves, coarse enough to
/// keep up on whatever phone this is, and once more at full size when it stops.
@MainActor
@Observable
final class Turntable {
    struct Stage: Equatable {
        var subject: Subject
        var studio: Studio
        var size: CGSize
        var scale: Double
        var facing: Double
    }

    private(set) var photograph: Photograph?
    /// True from the first touch until the full-size picture is back.
    private(set) var isTurning = false
    @ObservationIgnored private var stage: Stage?
    @ObservationIgnored private var yaw = 0.0
    @ObservationIgnored private var speed = 0.0
    @ObservationIgnored private var start: Double?
    @ObservationIgnored private var loop: Task<Void, Never>?
    /// Pixels per point while moving. Finds its own level.
    @ObservationIgnored private var draft = 1.5

    /// One full turn takes a little more than the width of the phone.
    private static let radiansPerPoint = 2 * Double.pi / 460
    private static let friction = 3.4

    /// Puts an object on, or changes its finish without losing the angle.
    func place(_ new: Stage) {
        guard new.size.width > 1, stage != new else { return }
        if stage?.subject == nil { yaw = new.facing }
        stage = new
        if let ready = Darkroom.finished(request(new, scale: new.scale)) { photograph = ready }
        run()
    }

    func drag(_ distance: Double) {
        let from = start ?? yaw
        start = from
        speed = 0
        yaw = from + distance * Self.radiansPerPoint
        run()
    }

    /// Lets go. `beyond` is how much further the finger was heading.
    func release(beyond: Double, coasts: Bool) {
        start = nil
        speed = coasts ? beyond * Self.radiansPerPoint * Self.friction : 0
        run()
    }

    /// An eighth of a turn, for VoiceOver.
    func step(_ direction: Double) {
        yaw += direction * .pi / 4
        run()
    }

    var degrees: Int {
        let turned = Int(((yaw - (stage?.facing ?? 0)) * 180 / .pi).rounded()) % 360
        return turned < 0 ? turned + 360 : turned
    }

    private func request(_ stage: Stage, scale: Double) -> PhotoRequest {
        // A round pot looks the same from every side, so the lamps follow a little way and the shine moves with the hand.
        let light = 0.45 * sin((yaw - stage.facing) * 0.6)
        return PhotoRequest(stage.subject, studio: stage.studio, yaw: yaw, light: light, size: stage.size, scale: scale, isTurning: true)
    }

    /// The first picture of a stage, before anyone has touched it.
    static func opening(_ stage: Stage) -> PhotoRequest {
        PhotoRequest(stage.subject, studio: stage.studio, yaw: stage.facing, size: stage.size, scale: stage.scale, isTurning: true)
    }

    private func run() {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            var last: PhotoRequest?, clock = ContinuousClock.now
            while !Task.isCancelled, let self, let next = self.next(after: last, since: &clock) {
                last = next.request
                let began = ContinuousClock.now
                guard let taken = await Darkroom.table.develop(next.request, keeping: next.isFinal) else { continue }
                if next.isFinal {
                    withAnimation(Motion.fade) { self.photograph = taken }
                } else {
                    self.photograph = taken
                    await self.pace(ContinuousClock.now - began)
                }
            }
            self?.loop = nil
            self?.isTurning = false
        }
    }

    /// The next picture worth taking, or nil when it has stopped and the last one was final.
    private func next(after last: PhotoRequest?, since clock: inout ContinuousClock.Instant) -> (request: PhotoRequest, isFinal: Bool)? {
        guard let stage else { return nil }
        let now = ContinuousClock.now, seconds = min((now - clock) / .seconds(1), 0.05)
        clock = now
        if speed != 0 {
            yaw += speed * seconds
            speed *= exp(-Self.friction * seconds)
            if abs(speed) < 0.04 { speed = 0 }
        }
        let moving = request(stage, scale: draft)
        if speed != 0 || (start != nil && moving != last) {
            isTurning = true
            return (moving, false)
        }
        let final = request(stage, scale: stage.scale)
        return final == last ? nil : (final, true)
    }

    /// Sharper when there is time to spare, coarser when there is not, and never faster than the screen.
    private func pace(_ taken: Duration) async {
        let frame = Duration.milliseconds(16)
        if taken > .milliseconds(24) { draft = max(draft * 0.85, 0.75) }
        if taken < .milliseconds(9), let stage { draft = min(draft * 1.06, stage.scale) }
        if taken < frame { try? await Task.sleep(for: frame - taken) }
    }
}

/// Half of a picture: the object, or the floor in front of it. Anything set between the two stands behind the object and on the floor.
struct TableTop: View {
    enum Part { case object, floor }

    let photograph: Photograph?
    let part: Part

    var body: some View {
        ZStack {
            Color.clear
            if let photograph {
                // Cut along the object's foot, on a whole point so the halves meet.
                let cut = photograph.object.maxY.rounded(), margin = photograph.margin
                PhotographView(photograph: photograph)
                    .mask(alignment: .top) {
                        Rectangle()
                            .frame(width: photograph.size.width + margin * 2, height: part == .object ? cut + margin : photograph.size.height + margin - cut)
                            .offset(y: part == .object ? -margin : cut)
                    }
                    .id(ObjectIdentifier(photograph.image))
                    .transition(.develop)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The object on its own page. Drag sideways to turn it; let go and it runs on for a moment.
struct TurntableView: View {
    let subject: Subject
    let facing: Double
    let name: String
    let table: Turntable
    let box: FrameBox
    @Environment(\.motion) private var motion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.isStandIn) private var isStandIn

    var body: some View {
        GeometryReader { proxy in
            let stage = Turntable.Stage(subject: subject, studio: .init(scheme), size: proxy.size, scale: scale, facing: facing)
            ZStack {
                if table.photograph == nil { OutlineView(request: Turntable.opening(stage)).transition(.develop) }
                TableTop(photograph: table.photograph, part: .object)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .onChange(of: stage, initial: true) { _, new in if !isStandIn { table.place(new) } }
            .onChange(of: table.photograph, initial: true) { _, now in box.photograph = now }
        }
        .tracksFrame(box)
        .contentShape(.rect)
        .onSidewaysDrag { table.drag($0.distance) } ended: { drag in
            table.release(beyond: drag.predictedDistance - drag.distance, coasts: !motion.isReduced)
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("Turned \(table.degrees) degrees")
        .accessibilityHint("Swipe up or down to turn it")
        .accessibilityAdjustableAction { table.step($0 == .increment ? 1 : -1) }
    }
}
