import SwiftUI

/// Home: the records on the shelf, and what is on the one facing you.
struct ShelfScreen: View {
    @Bindable var shelf: ShelfViewModel
    var player: PlayerViewModel
    var layout: StageLayout
    var looks: [RecordLook]
    var lift: Double
    var bottomSpace: CGFloat
    @Binding var pull: CGFloat
    @Binding var scroll: CGFloat
    /// The record, and a track to begin at if one was chosen.
    var play: (Album, Track.ID?) -> Void
    var more: (Track.ID) -> Void

    var body: some View {
        ShelfPage(albums: shelf.albums, looks: looks, facing: $shelf.facing, layout: layout, lift: lift, taken: player.album?.id, isPlaying: player.isPlaying,
                  bottomSpace: bottomSpace, pull: $pull, scroll: $scroll, play: { play($0, nil) }, toggle: { player.toggle() }) { album in
            AlbumDetails(album: album, current: player.album?.id == album.id ? player.track?.id : nil, isPlaying: player.isPlaying,
                         play: { play(album, $0) }, more: more)
        }
    }
}

#if DEBUG
#Preview("Shelf, dark") { PreviewStage("-state loaded -album 2", scheme: .dark) }
#Preview("Shelf, light") { PreviewStage("-state loaded -album 1", scheme: .light) }
#Preview("Something playing, dark") { PreviewStage("-state loaded -deck playing -album 4", scheme: .dark) }
#Preview("Something playing, light") { PreviewStage("-state loaded -deck playing -album 4", scheme: .light) }
#Preview("Empty, dark") { PreviewStage("-state empty", scheme: .dark) }
#Preview("Empty, light") { PreviewStage("-state empty", scheme: .light) }
#Preview("Loading, dark") { PreviewStage("-state loading", scheme: .dark) }
#Preview("Loading, light") { PreviewStage("-state loading", scheme: .light) }
#Preview("Error, dark") { PreviewStage("-state error", scheme: .dark) }
#Preview("Error, light") { PreviewStage("-state error", scheme: .light) }
#endif
