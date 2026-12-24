import SwiftUI

/// What is on, and what comes after it: dragged into order by the grips, swiped to the left to take out.
struct QueueSheet: View {
    var player: PlayerViewModel
    var readiness: Readiness
    var retry: () -> Void
    var goToShelf: () -> Void
    var onDismissed: () -> Void

    @Environment(\.palette) private var palette

    private var upcoming: [PlayQueue.Item] { Array(player.queue.upcoming) }

    var body: some View {
        BottomSheet(title: "Queue", subtitle: subtitle, onDismissed: onDismissed) {
            SheetStates(readiness: readiness, rows: 5, retry: retry) {
                if player.isUnsaved { UnsavedNotice { player.save() } }
                if let current = player.current { on(current.track, current.album) }
                if upcoming.isEmpty { empty } else { list }
            }
        }
    }

    private var subtitle: String? {
        guard readiness == .ready, !upcoming.isEmpty else { return nil }
        let left = upcoming.reduce(0) { $0 + (player.index[$1.track]?.track.seconds ?? 0) }
        return "\(upcoming.count) more, \(left.shortDuration)"
    }

    private func on(_ track: Track, _ album: Album) -> some View {
        HStack(spacing: 14) {
            RecordMascot(mood: player.isPlaying ? .playing : .waiting, album: album, size: 58).padding(.leading, -4)
            VStack(alignment: .leading, spacing: 0) {
                Text(track.title).type(.heading).foregroundStyle(palette.ink)
                Text(player.isPlaying ? "Playing now" : "On the deck").type(.label).foregroundStyle(palette.quiet)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            IconButton(icon: .shuffle, name: "Shuffle", isDim: !player.queue.isShuffled) { player.toggleShuffle() }
                .accessibilityAddTraits(player.queue.isShuffled ? .isSelected : [])
            IconButton(icon: player.queue.repeats == .one ? .repeatsOne : .repeats, name: "Repeat", isDim: player.queue.repeats == .off) { player.cycleRepeat() }
                .accessibilityValue(repeating).offset(x: 10).padding(.leading, -10)
        }
        .padding(.bottom, 14)
    }

    private var repeating: String {
        switch player.queue.repeats {
        case .off: "Off"
        case .all: "The whole queue"
        case .one: "This track"
        }
    }

    private var list: some View {
        ReorderRows(items: upcoming, move: { player.move($0, before: $1) }, remove: { player.remove($0.id) }) { item in
            if let entry = player.index[item.track] {
                TrackRow(track: entry.track, source: entry.album.title) { player.jump(to: item.id) }
            }
        }
    }

    private var empty: some View {
        SheetMessage(mood: .finished, title: player.current == nil ? "Nothing on the deck" : "Nothing after this",
                     message: player.current == nil ? "Choose a record and its tracks line up here." : "When this track ends, the needle lifts. Add more from any record on the shelf.",
                     action: "Go to the shelf", perform: goToShelf)
    }
}

/// When to stop.
struct SleepSheet: View {
    var player: PlayerViewModel
    var readiness: Readiness
    var retry: () -> Void
    var goToShelf: () -> Void
    var onDismissed: () -> Void

    var body: some View {
        BottomSheet(title: "Sleep timer", subtitle: readiness == .ready && player.current != nil ? "The needle lifts by itself" : nil, onDismissed: onDismissed) {
            SheetStates(readiness: readiness, rows: 6, retry: retry) {
                if player.current == nil {
                    SheetMessage(mood: .waiting, title: "Nothing is playing", message: "Put a record on first, then say when it should stop.", action: "Go to the shelf", perform: goToShelf)
                } else {
                    TimelineView(.periodic(from: .now, by: 20)) { choices(at: $0.date) }
                }
            }
        }
    }

    private func choices(at now: Date) -> some View {
        Choices(player: player, left: player.sleepMinutes(at: now))
    }

    private struct Choices: View {
        var player: PlayerViewModel
        var left: Int?
        @Environment(\.dismissSheet) private var dismiss

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if let left { ActionRow(title: "Stopping in \(left) min", isChosen: true) {}.allowsHitTesting(false) }
                ForEach([15, 30, 45, 60], id: \.self) { minutes in
                    ActionRow(title: minutes == 60 ? "In 1 hour" : "In \(minutes) minutes") { choose { player.setSleep(minutes: minutes) } }
                }
                ActionRow(title: "When this track ends", isChosen: player.sleep == .endOfTrack) { choose { player.setSleep(.endOfTrack) } }
                ActionRow(title: "When this side ends", isChosen: player.sleep == .endOfSide) { choose { player.setSleep(.endOfSide) } }
                if player.sleep != nil { WordButton(title: "Turn off") { choose { player.setSleep(nil) } }.padding(.top, 8) }
            }
        }

        private func choose(_ action: () -> Void) {
            action()
            dismiss()
        }
    }
}

#if DEBUG
#Preview("Queue, dark") { PreviewStage("-screen player -sheet queue", scheme: .dark) }
#Preview("Queue, light") { PreviewStage("-screen player -sheet queue", scheme: .light) }
#Preview("Queue empty, dark") { PreviewStage("-screen player -sheet queue -track 4", scheme: .dark) }
#Preview("Queue empty, light") { PreviewStage("-screen player -sheet queue -track 4", scheme: .light) }
#Preview("Queue loading, dark") { PreviewStage("-sheet queue -state loading", scheme: .dark) }
#Preview("Queue loading, light") { PreviewStage("-sheet queue -state loading", scheme: .light) }
#Preview("Queue error, dark") { PreviewStage("-sheet queue -state error", scheme: .dark) }
#Preview("Queue error, light") { PreviewStage("-sheet queue -state error", scheme: .light) }
#Preview("Sleep, dark") { PreviewStage("-screen player -sheet sleep", scheme: .dark) }
#Preview("Sleep, light") { PreviewStage("-screen player -sheet sleep", scheme: .light) }
#Preview("Sleep empty, dark") { PreviewStage("-sheet sleep -state loaded", scheme: .dark) }
#Preview("Sleep empty, light") { PreviewStage("-sheet sleep -state loaded", scheme: .light) }
#Preview("Sleep loading, dark") { PreviewStage("-sheet sleep -state loading", scheme: .dark) }
#Preview("Sleep loading, light") { PreviewStage("-sheet sleep -state loading", scheme: .light) }
#Preview("Sleep error, dark") { PreviewStage("-sheet sleep -state error", scheme: .dark) }
#Preview("Sleep error, light") { PreviewStage("-sheet sleep -state error", scheme: .light) }
#endif
