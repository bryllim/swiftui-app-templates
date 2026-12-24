import SwiftUI

/// What is written on the rim when the player is put away, and what a finger can do there.
struct RimControls: View {
    var player: PlayerViewModel
    var look: RecordLook
    var layout: StageLayout
    var open: () -> Void
    /// A drag upwards, in points, and then where it would end.
    var pulled: (CGFloat) -> Void
    var released: (CGFloat) -> Void

    @Environment(\.palette) private var palette

    /// Words on a pale record are dark, and on a deep one light.
    private var ink: Color { look.brightness > (palette.isNight ? 0.40 : 0.24) ? Color(white: 0.04) : Color(white: 0.98) }

    var body: some View {
        let radius = layout.deckRadius
        ZStack(alignment: .bottom) {
            Color.clear.contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 8).onChanged { pulled(-$0.translation.height) }.onEnded { released(-$0.predictedEndTranslation.height) })
                .onTapGesture(perform: open)
                .accessibilityElement()
                .accessibilityLabel(player.current.map { "\($0.track.title) by \($0.album.artist)" } ?? "")
                .accessibilityHint("Opens the player")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, open)
            CurvedText(text: player.track?.title ?? "", style: .label, radius: radius - 27, maximumWidth: layout.size.width * 0.62)
                .foregroundStyle(ink)
                .position(x: layout.size.width / 2, y: 22 + radius)
                .allowsHitTesting(false).accessibilityHidden(true)
            Button { player.toggle() } label: {
                IconView(player.isPlaying ? .pause : .play, size: 22).foregroundStyle(ink).frame(width: 64, height: 44).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            .padding(.bottom, max(layout.bottom, 14) - 12)
        }
        .frame(height: layout.peek + 22)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}
