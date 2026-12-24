import SwiftUI

/// The words and controls under the record. The record itself is `DeckStage`, which was here before this opened.
struct PlayerScreen: View {
    var player: PlayerViewModel
    var layout: StageLayout
    var open: (Sheet) -> Void
    var close: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    /// While the arm is held the words name what is under the needle, not what was playing.
    private var shownTrack: Track? {
        guard let aim = player.aim, let album = player.album else { return player.track }
        return album.tracks.first { $0.id == aim.track } ?? player.track
    }

    var body: some View {
        ZStack(alignment: .top) {
            PlayerClose(layout: layout, close: close)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    Group { if player.phase == .failed { failure } else { words } }.allowsHitTesting(false)
                    Spacer(minLength: 0)
                    if player.phase != .failed { sleep }
                }
                Spacer(minLength: 2)
                TimelineView(.periodic(from: .now, by: player.isPlaying ? 0.2 : 60)) { _ in line }
                Spacer(minLength: 2)
                controls
            }
            .padding(.horizontal, StageLayout.margin)
            .padding(.top, layout.wordsTop)
            .padding(.bottom, max(layout.bottom, 16) - 2)
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(shownTrack?.title ?? "").type(.title).foregroundStyle(palette.ink).lineLimit(1).minimumScaleFactor(0.6)
                .id(shownTrack?.id).transition(.blurFade)
                .accessibilityAddTraits(.isHeader)
            Text(player.phase == .finished ? "That was the last track" : player.album.map { $0.isMix ? $0.title : $0.artist } ?? "")
                .type(.body).foregroundStyle(palette.quiet).lineLimit(1).minimumScaleFactor(0.7)
        }
        .animation(environment.motion(Motion.fade), value: shownTrack?.id)
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("That didn't play").type(.title).foregroundStyle(palette.ink).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Text("Your place is kept. Press play again.").type(.body).foregroundStyle(palette.quiet).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private var sleep: some View {
        TimelineView(.periodic(from: .now, by: 20)) { timeline in
            let left = player.sleepMinutes(at: timeline.date)
            Button { open(.sleep) } label: {
                HStack(spacing: 5) {
                    if let left { Text("\(left) min").type(.figure) }
                    IconView(.sleep, size: 22)
                }
                .foregroundStyle(player.sleep == nil ? palette.quiet : palette.ink)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(left.map { "\($0) minutes left" } ?? (player.sleep == .endOfTrack ? "When this track ends" : player.sleep == .endOfSide ? "When this side ends" : "Off"))
        }
    }

    private var line: some View {
        let track = shownTrack, seconds = player.place?.seconds ?? 0
        return VStack(spacing: 0) {
            GrooveLine(loudness: track?.id == player.track?.id ? player.groove : [], length: track?.seconds ?? 0, position: seconds, isAiming: player.aim != nil,
                       aim: { player.aim(atSeconds: $0) }, drop: { player.drop() })
            HStack {
                Text(seconds.clockTime)
                Spacer()
                Text((track?.seconds ?? 0).clockTime)
            }
            .type(.figure).foregroundStyle(palette.quiet).accessibilityHidden(true)
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Button { player.setSpeed(player.speed == .thirtyThree ? .fortyFive : .thirtyThree) } label: {
                Text(player.speed.rawValue).type(.button).foregroundStyle(player.speed == .thirtyThree ? palette.quiet : palette.ink)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Speed").accessibilityValue("\(player.speed.rawValue) turns a minute")
            Spacer()
            IconButton(icon: .previous, name: "Previous track", size: 28) { player.previous() }
            Spacer()
            PlayButton(isPlaying: player.isPlaying, name: player.phase == .failed ? "Try again" : player.isPlaying ? "Pause" : "Play", size: 64) { player.toggle() }
            Spacer()
            IconButton(icon: .next, name: "Next track", size: 28) { player.next() }
            Spacer()
            IconButton(icon: .queue, name: "Queue", isDim: true) { open(.queue) }.offset(x: 10)
        }
    }
}

/// The way out, above the record where nothing else is.
struct PlayerClose: View {
    var layout: StageLayout
    var close: () -> Void

    var body: some View {
        IconButton(icon: .down, name: "Put the player away", action: close)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, StageLayout.margin - 10)
            .padding(.top, layout.top + 2)
    }
}

/// The player when there is no record on the deck: still looking, nothing chosen, or something went wrong.
struct BareDeck: View {
    var readiness: Readiness
    var layout: StageLayout
    var retry: () -> Void
    var close: () -> Void

    /// How far down a message too long for the screen has been read.
    @State private var scroll: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            switch readiness {
            case .loading: DeckSkeleton(layout: layout)
            case .failed(let failure):
                StateMessage(mood: .warped, title: "The deck didn't load", message: "Nothing has been lost. What was playing is still on this phone.", action: "Try again", layout: layout, failure: failure, scroll: $scroll, perform: retry)
            case .ready:
                StateMessage(mood: .waiting, title: "Nothing on the deck", message: "Pull a record down from the shelf and it plays here.", action: "Go to the shelf", layout: layout, scroll: $scroll, perform: close)
            }
            TopFade(layout: layout, scroll: scroll)
            PlayerClose(layout: layout, close: close)
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

#if DEBUG
#Preview("Playing, dark") { PreviewStage("-screen player -album 2", scheme: .dark) }
#Preview("Playing, light") { PreviewStage("-screen player -album 0", scheme: .light) }
#Preview("No sound, dark") { PreviewStage("-screen player -album 1 -deck failing", scheme: .dark) }
#Preview("No sound, light") { PreviewStage("-screen player -album 1 -deck failing", scheme: .light) }
#Preview("Finished, dark") { PreviewStage("-screen player -album 1 -deck finished", scheme: .dark) }
#Preview("Finished, light") { PreviewStage("-screen player -album 1 -deck finished", scheme: .light) }
#Preview("Empty, dark") { PreviewStage("-screen player -deck none", scheme: .dark) }
#Preview("Empty, light") { PreviewStage("-screen player -deck none", scheme: .light) }
#Preview("Loading, dark") { PreviewStage("-screen player -state loading", scheme: .dark) }
#Preview("Loading, light") { PreviewStage("-screen player -state loading", scheme: .light) }
#Preview("Error, dark") { PreviewStage("-screen player -state error", scheme: .dark) }
#Preview("Error, light") { PreviewStage("-screen player -state error", scheme: .light) }
#endif
