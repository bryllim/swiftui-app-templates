import SwiftUI

/// One track of a record, or of a mix.
struct TrackRow: View {
    var track: Track
    /// Where it came from, for lists that mix records.
    var source: String?
    /// The needle is on it.
    var isCurrent = false
    var isPlaying = false
    var play: () -> Void
    var more: (() -> Void)?

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 0) {
            Button(action: play) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(track.title).type(.body).foregroundStyle(palette.ink).multilineTextAlignment(.leading)
                        if let source { Text(source).type(.label).foregroundStyle(palette.quiet) }
                        if typeSize.isAccessibilitySize { time }
                    }
                    if isCurrent { IconView(isPlaying ? .play : .pause, size: 13).foregroundStyle(palette.ink) }
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize { time }
                }
                .padding(.vertical, 8).frame(minHeight: 52).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([track.title, source, track.seconds.spokenTime].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(isCurrent ? isPlaying ? "Playing" : "Paused" : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, play)
            if let more { IconButton(icon: .more, name: "More for \(track.title)", isDim: true, action: more).offset(x: 10) }
        }
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var time: some View { Text(track.seconds.clockTime).type(.figure).foregroundStyle(palette.quiet) }
}

/// Everything written on the back of the sleeve: both sides, how long they are, the notes, and what it is pressed in.
struct AlbumDetails: View {
    var album: Album
    var current: Track.ID?
    var isPlaying: Bool
    var play: (Track.ID) -> Void
    var more: (Track.ID) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Side.allCases, id: \.self) { side in
                let tracks = album.tracks(on: side)
                if !tracks.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Side \(side.rawValue)").type(.heading).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Text(tracks.reduce(0) { $0 + $1.seconds }.shortDuration).type(.figure).foregroundStyle(palette.quiet)
                    }
                    .padding(.top, side == .a ? 0 : 30).padding(.bottom, 4)
                    ForEach(tracks) { track in
                        TrackRow(track: track, isCurrent: track.id == current, isPlaying: isPlaying, play: { play(track.id) }, more: { more(track.id) })
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(album.notes).type(.body).foregroundStyle(palette.ink).lineSpacing(4)
                Text("Pressed in \(album.pressing.name.lowercased()), \(String(album.year)).").type(.body).foregroundStyle(palette.quiet)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 34)
        }
    }
}
