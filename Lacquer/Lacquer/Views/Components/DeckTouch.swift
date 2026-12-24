import SwiftUI

/// Everything a finger can do to the deck: swing the arm, turn the record, or push the record aside for the next track.
struct DeckTouch: View {
    var player: PlayerViewModel
    var layout: StageLayout
    @Binding var slide: CGFloat

    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @State private var hand: DeckHand
    /// Falls back to false by itself if the system takes the touch away.
    @GestureState private var isTouched = false

    init(player: PlayerViewModel, layout: StageLayout, motion: DeckMotion, slide: Binding<CGFloat>) {
        (self.player, self.layout) = (player, layout)
        _slide = slide
        _hand = State(initialValue: DeckHand(player: player, motion: motion))
    }

    var body: some View {
        let deck = layout.deck
        Color.clear
            .contentShape(DeckTouchArea(deck: deck))
            .gesture(DragGesture(minimumDistance: 6)
                .updating($isTouched) { _, isTouched, _ in isTouched = true }
                .onChanged { drag in
                    switch hand.move(Self.touch(drag), on: deck) {
                    case .crossedGap: haptics?.gap()
                    case .pushed(let distance): slide = distance
                    case nil: break
                    }
                }
                .onEnded { land(hand.release(Self.touch($0), on: deck, width: layout.size.width)) })
            .onChange(of: isTouched) { if !isTouched { land(hand.cancel()) } }
            .accessibilityElement()
            .accessibilityLabel(player.track.map { "Record, \($0.title)" } ?? "Record")
            .accessibilityValue(player.isPlaying ? "Playing" : "Stopped")
            .accessibilityAction(named: "Next track") { player.next() }
            .accessibilityAction(named: "Previous track") { player.previous() }
            .accessibilityAction(named: "Forward 10 seconds") { player.seek(to: player.seconds + 10) }
            .accessibilityAction(named: "Back 10 seconds") { player.seek(to: player.seconds - 10) }
    }

    private static func touch(_ drag: DragGesture.Value) -> DeckHand.Touch {
        DeckHand.Touch(start: drag.startLocation, location: drag.location, predicted: drag.predictedEndLocation)
    }

    private func land(_ landing: DeckHand.Landing?) {
        switch landing {
        case .needle: haptics?.needle()
        case .next: push(isNext: true)
        case .previous: push(isNext: false)
        case .back: withAnimation(environment.motion(Motion.settle)) { slide = 0 }
        case nil: break
        }
    }

    private func push(isNext: Bool) {
        let off = (isNext ? -1.35 : 1.6) * layout.size.width
        withAnimation(environment.motion(.easeIn(duration: 0.20))) { slide = off } completion: {
            isNext ? player.next() : player.previous()
            slide = -off
            withAnimation(environment.motion(Motion.carry)) { slide = 0 }
        }
    }
}

/// The record, and everywhere beside it that the arm can be.
struct DeckTouchArea: Shape {
    var deck: DeckGeometry

    func path(in rect: CGRect) -> Path {
        let record = Path(ellipseIn: CGRect(x: deck.centre.x - deck.radius, y: deck.centre.y - deck.radius, width: deck.radius * 2, height: deck.radius * 2))
        // Joined, not added: two outlines drawn opposite ways would cancel where they cross.
        return record.union(Self.arm(deck, deck.arm.parked)).union(Self.arm(deck, deck.arm.angle(at: 0.97)))
    }

    /// The half of the arm nearest the needle. The rest is out of the way of fingers.
    private static func arm(_ deck: DeckGeometry, _ angle: Double) -> Path {
        let head = deck.needle(angle), middle = CGPoint(x: (head.x + deck.pivot.x) / 2, y: (head.y + deck.pivot.y) / 2)
        return Path { $0.move(to: middle); $0.addLine(to: head) }.strokedPath(StrokeStyle(lineWidth: 52, lineCap: .round))
    }

    static func isArm(_ point: CGPoint, deck: DeckGeometry, angle: Double) -> Bool { arm(deck, angle).contains(point) }
}

private struct HapticsKey: EnvironmentKey { static let defaultValue: Haptics? = nil }

extension EnvironmentValues {
    var haptics: Haptics? {
        get { self[HapticsKey.self] }
        set { self[HapticsKey.self] = newValue }
    }
}
