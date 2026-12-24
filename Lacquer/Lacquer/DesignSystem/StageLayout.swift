import SwiftUI

/// Where everything stands, worked out once from the size of the screen so that the shelf, the deck and the room agree.
struct StageLayout: Equatable {
    var size: CGSize
    var top: CGFloat
    var bottom: CGFloat
    /// At the largest text sizes the record gives some of its room to the words.
    var isLargeText = false

    static let margin: CGFloat = 24

    // MARK: Shelf

    var shelfRadius: CGFloat { min(size.width * 0.372, size.height * 0.171) }
    /// Where the record facing you is.
    var facing: CGPoint { CGPoint(x: size.width / 2, y: max(top + 44, size.height * 0.115) + shelfRadius + size.height * 0.018) }
    /// The line the records stand on.
    var floor: CGFloat { facing.y + shelfRadius }
    var titleTop: CGFloat { plinthFront(0) + size.height * 0.014 }

    // MARK: Deck

    var deckRadius: CGFloat { min(size.width * 0.60, size.height * 0.275) * (isLargeText ? 0.80 : 1) }

    /// Where the record lies in the player: low enough to leave the way out clear above it.
    var deck: DeckGeometry { DeckGeometry(centre: CGPoint(x: size.width * 0.272, y: max(top + 48, 62) + deckRadius), radius: deckRadius) }

    /// How much of the rim shows along the bottom when the player is put away.
    var peek: CGFloat { 62 + max(bottom, 14) }

    /// The record's middle at each stage of opening: 0 is only its rim in view, 1 is the player.
    func centre(lift: Double) -> CGPoint {
        let low = CGPoint(x: size.width / 2, y: size.height + deckRadius - peek)
        // It comes up first and across after, the way a hand would bring it.
        let across = lift * lift * (3 - 2 * lift)
        return CGPoint(x: low.x + (deck.centre.x - low.x) * across, y: low.y + (deck.centre.y - low.y) * lift)
    }

    /// Where the words under the record begin.
    var wordsTop: CGFloat { deck.centre.y + deckRadius + size.height * 0.046 }

    // MARK: Plinth

    func plinthBack(_ tilt: Double) -> CGFloat { mix(floor - shelfRadius * 0.24, -size.height * 0.5, tilt) }
    /// Near enough under the shelf to leave half the screen for what is on the record. Seen from above, the edge is out of the picture.
    func plinthFront(_ tilt: Double) -> CGFloat { mix(floor + size.height * 0.112, size.height * 1.2, tilt) }

    private func mix(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * t }
}
