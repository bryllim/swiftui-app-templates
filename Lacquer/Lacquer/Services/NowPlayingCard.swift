import Foundation
#if os(iOS)
import MediaPlayer
import UIKit
#endif

/// What the lock screen and headphones may ask for.
@MainActor
struct RemoteCommands {
    var play: () -> Void
    var pause: () -> Void
    var next: () -> Void
    var previous: () -> Void
    var seek: (Double) -> Void
}

struct NowPlayingInfo: Equatable, Sendable {
    var title: String
    /// The record it is on, which is a mix if it was played from one.
    var record: Album
    var length: Double
    var position: Double
    var rate: Double
}

@MainActor
protocol NowPlayingCard: AnyObject {
    func connect(_ commands: RemoteCommands)
    func show(_ info: NowPlayingInfo?)
}

@MainActor
final class NoCard: NowPlayingCard {
    func connect(_ commands: RemoteCommands) {}
    func show(_ info: NowPlayingInfo?) {}
}

#if os(iOS)
/// The lock screen and Control Centre.
@MainActor
final class SystemNowPlayingCard: NowPlayingCard {
    /// Large enough for the lock screen, and a megabyte and a half each.
    nonisolated private static let side = 600
    /// Enough for the whole shelf, so each record is only drawn once.
    private static let capacity = 8

    private var pictures: [(look: RecordLook, artwork: MPMediaItemArtwork)] = []
    private var drawing: Task<Void, Never>?
    private var wanted: RecordLook?
    private var shown: (info: NowPlayingInfo, at: Date)?

    func connect(_ commands: RemoteCommands) {
        let centre = MPRemoteCommandCenter.shared()
        centre.playCommand.addTarget { _ in MainActor.assumeIsolated { commands.play() }; return .success }
        centre.pauseCommand.addTarget { _ in MainActor.assumeIsolated { commands.pause() }; return .success }
        centre.nextTrackCommand.addTarget { _ in MainActor.assumeIsolated { commands.next() }; return .success }
        centre.previousTrackCommand.addTarget { _ in MainActor.assumeIsolated { commands.previous() }; return .success }
        centre.changePlaybackPositionCommand.addTarget { event in
            guard let time = (event as? MPChangePlaybackPositionCommandEvent)?.positionTime else { return .commandFailed }
            MainActor.assumeIsolated { commands.seek(time) }
            return .success
        }
    }

    func show(_ info: NowPlayingInfo?) {
        guard let info else {
            (shown, wanted) = (nil, nil)
            drawing?.cancel()
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        shown = (info, Date())
        write()
        draw(RecordLook(info.record))
    }

    private func write() {
        guard let (info, at) = shown else { return }
        var contents: [String: Any] = [
            MPMediaItemPropertyTitle: info.title, MPMediaItemPropertyArtist: info.record.artist, MPMediaItemPropertyAlbumTitle: info.record.title,
            // The picture can arrive a moment after the rest, and the music has moved on by then.
            MPMediaItemPropertyPlaybackDuration: info.length, MPNowPlayingInfoPropertyElapsedPlaybackTime: info.position + Date().timeIntervalSince(at) * info.rate,
            MPNowPlayingInfoPropertyPlaybackRate: info.rate
        ]
        let look = RecordLook(info.record)
        if let picture = pictures.first(where: { $0.look == look }) { contents[MPMediaItemPropertyArtwork] = picture.artwork }
        let centre = MPNowPlayingInfoCenter.default()
        centre.nowPlayingInfo = contents
        centre.playbackState = info.rate > 0 ? .playing : .paused
    }

    /// Has the record drawn, unless it has been or is being.
    private func draw(_ look: RecordLook) {
        guard wanted != look else { return }
        wanted = look
        drawing?.cancel()
        guard !pictures.contains(where: { $0.look == look }) else { return }
        drawing = Task {
            let image = await Task.detached(priority: .utility) { RecordPortrait.image(of: look, side: Self.side).map { UIImage(cgImage: $0) } }.value
            guard !Task.isCancelled, let image else { return }
            pictures.append((look, Self.artwork(image)))
            if pictures.count > Self.capacity { pictures.removeFirst() }
            write()
        }
    }

    /// The system asks for the picture on whichever thread it likes. A closure made on the main actor would stop the app there, so this one is not.
    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
#endif
