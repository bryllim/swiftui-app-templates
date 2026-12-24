import Foundation
import Observation

/// Runs the deck: what is on it, whether it is turning, and where the needle is.
@MainActor
@Observable
final class PlayerViewModel {
    /// What the deck is doing, which decides how the record looks.
    enum Phase: Equatable { case empty, waiting, playing, finished, failed }

    private(set) var phase = Phase.empty
    private(set) var speed = Speed.thirtyThree
    /// Set while a finger is on the arm or the groove line: where the needle would land.
    private(set) var aim: SidePlan.Place?
    private(set) var isHeld = false
    /// How loud the track on the deck is along its length. Empty until it has been measured.
    private(set) var groove: [Float] = []
    /// The last change could not be written down.
    private(set) var isUnsaved = false
    /// Changed by the queue's own controls, in PlayerViewModel+Queue.swift.
    var queue = PlayQueue()
    var sleep: SleepTimer?

    /// The record the queue was started from, if it was started from one.
    private var chosen: Album?
    @ObservationIgnored private(set) var index = TrackIndex()
    @ObservationIgnored let undo: UndoViewModel
    @ObservationIgnored let now: () -> Date
    @ObservationIgnored var sleeping: Task<Void, Never>?
    @ObservationIgnored private let player: any RecordPlayer
    @ObservationIgnored private let repository: any LibraryRepository
    @ObservationIgnored private let card: any NowPlayingCard
    @ObservationIgnored private var log = PlayLog()
    @ObservationIgnored private var isCued = false
    @ObservationIgnored private var starts = 0
    @ObservationIgnored private var wasPlaying = false
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var measured: Track.ID?

    init(player: any RecordPlayer, repository: any LibraryRepository, card: any NowPlayingCard = NoCard(),
         undo: UndoViewModel = UndoViewModel(), now: @escaping () -> Date = { Date() }) {
        (self.player, self.repository, self.card, self.undo, self.now) = (player, repository, card, undo, now)
        player.onEnd = { [weak self] in self?.ended() }
        player.onInterruption = { [weak self] in self?.interrupted($0) }
        card.connect(RemoteCommands(
            play: { [weak self] in self?.play() }, pause: { [weak self] in self?.pause() },
            next: { [weak self] in self?.next() }, previous: { [weak self] in self?.previous() },
            seek: { [weak self] in self?.seek(to: $0) }))
    }

    // MARK: What is on

    /// The track under the needle and the record on the deck. A track played from a mix is on the mix's record, not its own.
    var current: (track: Track, album: Album)? {
        guard let id = queue.current?.track, let entry = index[id] else { return nil }
        return (entry.track, chosen.flatMap { $0.side(of: id) == nil ? nil : $0 } ?? entry.album)
    }

    var track: Track? { current?.track }
    var album: Album? { current?.album }
    var isPlaying: Bool { phase == .playing }
    /// Which side is facing up.
    var side: Side { current.flatMap { $0.album.side(of: $0.track.id) } ?? .a }
    var plan: SidePlan { SidePlan(album?.tracks(on: side) ?? []) }

    /// Where the needle is, in seconds. Read it as often as you like: it is worked out, not stored.
    var seconds: Double { isCued ? player.seconds : resting }
    @ObservationIgnored private var resting = 0.0

    var place: SidePlan.Place? { aim ?? track.map { SidePlan.Place(track: $0.id, seconds: seconds) } }

    /// How far the needle is from the spindle, with the rim at 1.
    var needleRadius: Double { place.map(plan.radius) ?? SidePlan.outermost }

    // MARK: Starting up

    /// Learns the records and goes back to where things were left, with the needle up.
    func restore(albums: [Album], library: Library) {
        index = TrackIndex(albums)
        speed = library.speed
        player.setSpeed(speed.rate)
        guard phase == .empty, let item = library.queue.current, let known = index[item.track] else { return }
        queue = library.queue
        chosen = library.mixes.first { $0.recordID == library.onDeck }.map(index.press) ?? albums.first { $0.id == library.onDeck }
        resting = min(max(library.position, 0), known.track.seconds)
        phase = .waiting
        announce()
        measure()
    }

    /// A mix has been changed or renamed while it was on the deck.
    func refresh(_ album: Album) { if chosen?.id == album.id { chosen = album } }

    // MARK: Controls

    func play(_ album: Album, from track: Track.ID? = nil) {
        guard !album.tracks.isEmpty else { return }
        chosen = album
        queue.play(album.tracks.map(\.id), startingAt: album.tracks.firstIndex { $0.id == track } ?? 0)
        start(at: 0)
    }

    /// Has a record's first track ready, for when it is chosen.
    func prepare(_ album: Album) {
        if let first = album.tracks.first { player.prepare(first) }
    }

    func toggle() { isPlaying ? pause() : play() }

    func play() {
        switch phase {
        case .empty, .playing: return
        case .finished:
            // Everything has been heard, so begin the queue again.
            guard let first = queue.items.first else { return }
            _ = queue.jump(to: first.id)
            start(at: 0)
        case .waiting, .failed: isCued ? lower() : start(at: resting)
        }
    }

    func pause() {
        guard isPlaying else { return }
        player.pause()
        phase = .waiting
        log.needleUp(at: now())
        announce()
        save()
    }

    func next() {
        let wasPlaying = isPlaying
        guard queue.skip() != nil else { return finish() }
        change(playing: wasPlaying)
    }

    /// Back to the start of this track or, if that is where we are, to the one before.
    func previous() {
        let wasPlaying = isPlaying
        if seconds > 3 || queue.back() == nil { return seek(to: 0) }
        change(playing: wasPlaying)
    }

    func seek(to seconds: Double) {
        guard let track else { return }
        let goal = min(max(seconds, 0), track.seconds - 0.2)
        if isCued { player.seek(to: goal) } else { resting = goal }
        if phase == .finished { phase = .waiting }
        announce()
        save()
    }

    func setSpeed(_ speed: Speed) {
        self.speed = speed
        player.setSpeed(speed.rate)
        announce()
        store { $0.speed = speed }
    }

    // MARK: By hand

    /// The arm has been picked up and is over some other part of the side.
    func aim(atRadius radius: Double) {
        if let place = plan.place(at: radius) { hover(place) }
    }

    /// The same, along the groove line of this track.
    func aim(atSeconds seconds: Double) {
        guard let track else { return }
        hover(SidePlan.Place(track: track.id, seconds: min(max(seconds, 0), track.seconds)))
    }

    private func hover(_ place: SidePlan.Place) {
        if aim == nil {
            player.pause()
            log.needleUp(at: now())
        }
        aim = place
    }

    /// Lowers the needle wherever it was being held.
    func drop() {
        guard let aim else { return }
        self.aim = nil
        let wasPlaying = isPlaying
        if aim.track == track?.id {
            seek(to: aim.seconds)
            if wasPlaying { lower() }
        } else {
            if queue.jump(toTrack: aim.track) == nil { return }
            change(playing: wasPlaying, at: aim.seconds)
        }
    }

    /// A finger on the record. `degrees` a second is how fast it is being turned.
    func turnByHand(degreesPerSecond: Double) {
        if !isHeld {
            isHeld = true
            // A hand can turn a record that was standing still, and it is heard.
            if isCued, phase == .waiting { try? player.play() }
        }
        player.hold(at: min(max(degreesPerSecond / Speed.degreesPerSecond, -4), 4))
    }

    /// Lets the record go. It runs on or slows down by itself.
    func letGo() {
        guard isHeld else { return }
        isHeld = false
        player.hold(at: nil)
        if phase == .waiting { player.pause() }
        announce()
        save()
    }

    // MARK: Inside

    private func start(at seconds: Double) {
        guard let track else { return }
        log.close()
        (phase, isCued, resting) = (.playing, false, seconds)
        starts += 1
        let mine = starts
        announce()
        Task {
            let isReady = await player.cue(track, at: seconds)
            // Something else may have been chosen while this was being made ready.
            guard mine == starts else { return }
            guard isReady else { phase = .failed; return }
            isCued = true
            if phase == .playing { lower() }
            measure()
            prepareNext()
        }
        save()
    }

    /// Goes to whatever the queue is now at, playing or with the needle up.
    func change(playing: Bool, at seconds: Double = 0) {
        guard !playing else { return start(at: seconds) }
        log.close()
        starts += 1
        (isCued, resting, phase) = (false, seconds, .waiting)
        player.pause()
        announce()
        measure()
        save()
    }

    private func lower() {
        do {
            try player.play()
            phase = .playing
            if let track { log.needleDown(on: track.id, at: now()) }
            announce()
        } catch {
            player.pause()
            phase = .failed
        }
    }

    private func ended() {
        let before = current
        write()
        guard queue.finish() != nil else { return finish() }
        let isSameSide = before?.album.id == album?.id && before.flatMap { $0.album.side(of: $0.track.id) } == side
        if sleep == .endOfTrack || (sleep == .endOfSide && !isSameSide) {
            setSleep(nil)
            return change(playing: false)
        }
        start(at: 0)
    }

    private func finish() {
        player.pause()
        log.needleUp(at: now())
        write()
        log.close()
        setSleep(nil)
        resting = track?.seconds ?? 0
        isCued = false
        phase = queue.isEmpty ? .empty : .finished
        announce()
        save()
    }

    private func interrupted(_ interruption: Interruption) {
        switch interruption {
        case .began:
            wasPlaying = isPlaying
            pause()
        case .ended(let mayResume):
            if mayResume, wasPlaying { play() }
            wasPlaying = false
        case .unplugged:
            wasPlaying = false
            pause()
        }
    }

    func prepareNext() {
        if isPlaying, let next = queue.following, let track = index[next.track]?.track { player.prepare(track) }
    }

    /// Finds out how loud the track on the deck is, for the line it is drawn as.
    private func measure() {
        guard let track, measured != track.id else { return }
        (measured, groove) = (track.id, [])
        Task {
            let found = await player.groove(of: track)
            if measured == track.id { groove = found }
        }
    }

    private func announce() {
        guard let current else { return card.show(nil) }
        card.show(NowPlayingInfo(title: current.track.title, record: current.album, length: current.track.seconds,
                                 position: seconds, rate: isPlaying ? speed.rate : 0))
    }

    // MARK: Remembering

    /// Remembers where we are, for the next launch.
    func save() {
        let queue = queue, position = seconds, onDeck = chosen?.id
        store { ($0.queue, $0.position, $0.onDeck) = (queue, position, onDeck) }
        write()
    }

    /// Writes down the listen that is going on, so that it is not lost if the app is closed in the middle of it.
    private func write() {
        if let play = log.current(at: now()) { store { $0.log(play) } }
    }

    private func store(_ change: @escaping @Sendable (inout Library) -> Void) {
        let before = saving
        saving = Task { [repository] in
            await before?.value
            do {
                try await repository.update(change)
                isUnsaved = false
            } catch { isUnsaved = true }
        }
    }

    /// Waits until everything asked for so far has been written.
    func settled() async { await saving?.value }
}
