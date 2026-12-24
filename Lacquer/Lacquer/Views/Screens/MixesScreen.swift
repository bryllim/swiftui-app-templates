import SwiftUI

/// Records you have pressed yourself, on a shelf of their own. Their tracks can be dragged into order and swiped away.
struct MixesScreen: View {
    @Bindable var mixes: MixesViewModel
    var player: PlayerViewModel
    var layout: StageLayout
    var lift: Double
    var bottomSpace: CGFloat
    @Binding var pull: CGFloat
    @Binding var scroll: CGFloat
    var play: (Album, Track.ID?) -> Void
    var open: (Sheet) -> Void
    /// The way on when there is nothing here.
    var make: () -> Void
    var retry: () -> Void

    var body: some View {
        switch mixes.state {
        case .loading: ShelfSkeleton(layout: layout)
        case .empty:
            StateMessage(mood: .sleeved, title: "No mixes yet", message: "A mix is a record of your own. Its colour is poured from the records its tracks came from.",
                         action: "Make a mix", layout: layout, scroll: $scroll, perform: make).fade(lift, from: 0.4, to: 0)
        case .failed(let failure):
            StateMessage(mood: .warped, title: "Your mixes didn't load", message: "Nothing has been lost. They are still on this phone.",
                         action: "Try again", layout: layout, failure: failure, scroll: $scroll, perform: retry)
        case .loaded: shelf
        }
    }

    private var shelf: some View {
        let records = mixes.records
        return ShelfPage(albums: records, looks: records.map { RecordLook($0) }, facing: $mixes.facing, layout: layout, lift: lift, taken: player.album?.id,
                         isPlaying: player.isPlaying, bottomSpace: bottomSpace, pull: $pull, scroll: $scroll, play: { play($0, nil) }, toggle: { player.toggle() },
                         more: { if let mix = mixes.current { open(.mix(mix.id)) } }) { record in
            if let mix = mixes.mixes.first(where: { $0.recordID == record.id }) {
                MixTracks(mix: mix, record: record, mixes: mixes, player: player, play: { play(record, $0) }) { open(.pick(mix.id)) }
            }
        }
    }
}

/// The tracks of one mix.
private struct MixTracks: View {
    var mix: Mix
    var record: Album
    var mixes: MixesViewModel
    var player: PlayerViewModel
    var play: (Track.ID) -> Void
    var addTracks: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if mixes.isUnsaved { UnsavedNotice { mixes.save() } }
            HStack(alignment: .firstTextBaseline) {
                Text("\(mix.tracks.count) \(mix.tracks.count == 1 ? "track" : "tracks")").type(.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(record.seconds.shortDuration).type(.figure).foregroundStyle(palette.quiet)
            }
            .padding(.bottom, 4)
            if mix.tracks.isEmpty {
                Text("There is nothing on this one yet.").type(.body).foregroundStyle(palette.quiet).padding(.vertical, 12)
            }
            ReorderRows(items: mix.rows, move: { mixes.move($0, before: $1, in: mix.id) }, remove: { mixes.remove($0.id, from: mix.id) }) { row in
                if let entry = mixes.index[row.track] {
                    let isOn = player.album?.id == record.id && player.track?.id == row.track
                    TrackRow(track: entry.track, source: entry.album.title, isCurrent: isOn, isPlaying: player.isPlaying) { play(row.track) }
                }
            }
            WordButton(title: "Add tracks", action: addTracks).padding(.top, 12)
            Text(record.notes).type(.body).foregroundStyle(palette.quiet).padding(.top, 20)
        }
    }
}

#if DEBUG
#Preview("Mixes, dark") { PreviewStage("-screen mixes -state loaded", scheme: .dark) }
#Preview("Mixes, light") { PreviewStage("-screen mixes -state loaded", scheme: .light) }
#Preview("Empty, dark") { PreviewStage("-screen mixes -state empty", scheme: .dark) }
#Preview("Empty, light") { PreviewStage("-screen mixes -state empty", scheme: .light) }
#Preview("Loading, dark") { PreviewStage("-screen mixes -state loading", scheme: .dark) }
#Preview("Loading, light") { PreviewStage("-screen mixes -state loading", scheme: .light) }
#Preview("Error, dark") { PreviewStage("-screen mixes -state error", scheme: .dark) }
#Preview("Error, light") { PreviewStage("-screen mixes -state error", scheme: .light) }
#endif
