import Foundation
import Observation

/// The records you have made yourself.
@MainActor
@Observable
final class MixesViewModel {
    private(set) var state = LoadState<[Mix]>.loading
    /// Which one is facing you.
    var facing = 0
    /// The last change could not be written down.
    private(set) var isUnsaved = false
    private(set) var index = TrackIndex()

    @ObservationIgnored private let repository: any LibraryRepository
    @ObservationIgnored private let undo: UndoViewModel
    @ObservationIgnored private let now: () -> Date
    /// Told when a mix changes, in case it is on the deck.
    @ObservationIgnored private let onChange: (Album) -> Void
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?

    init(repository: any LibraryRepository, undo: UndoViewModel = UndoViewModel(), now: @escaping () -> Date = { Date() }, onChange: @escaping (Album) -> Void = { _ in }) {
        (self.repository, self.undo, self.now, self.onChange) = (repository, undo, now, onChange)
    }

    var mixes: [Mix] { state.value ?? [] }
    /// The mixes, pressed.
    var records: [Album] { mixes.map(index.press) }
    var current: Mix? { mixes.indices.contains(facing) ? mixes[facing] : nil }

    func mix(_ id: Mix.ID) -> Mix? { mixes.first { $0.id == id } }

    /// The screen and a sheet over it may both ask. They share one answer.
    func load() async {
        let task = loading ?? Task { await read() }
        loading = task
        await task.value
        loading = nil
    }

    private func read() async {
        if state.value == nil { state = .loading }
        do {
            let albums = try await repository.albums(), library = try await repository.library()
            index = TrackIndex(albums)
            show(library.mixes)
        } catch is CancellationError {
        } catch { state = .failed(LoadFailure(error)) }
    }

    // MARK: Changing

    /// The name to use: trimmed, never empty, never endless.
    static func tidy(_ title: String) -> String {
        let words = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? "New mix" : String(words.prefix(Mix.longestTitle))
    }

    @discardableResult
    func make(_ title: String, tracks: [Track.ID]) -> Mix {
        let mix = Mix(id: UUID(), title: Self.tidy(title), tracks: tracks, made: now())
        // The newest goes first, facing you.
        apply([mix] + mixes)
        facing = 0
        return mix
    }

    func rename(_ id: Mix.ID, to title: String) { change(id) { $0.title = Self.tidy(title) } }
    /// Changes everything on a mix at once. If that takes anything off, it can be put back.
    func setTracks(_ tracks: [Track.ID], of id: Mix.ID) {
        guard let before = mix(id)?.tracks, before != tracks else { return }
        change(id) { $0.tracks = tracks }
        let gone = before.count { !tracks.contains($0) }
        if gone > 0 { undo.offer("Removed \(gone) \(gone == 1 ? "track" : "tracks")") { [weak self] in self?.change(id) { $0.tracks = before } } }
    }

    func add(_ track: Track.ID, to id: Mix.ID) { change(id) { $0.tracks.append(track) } }

    /// Moves a mix along the shelf by a number of places.
    func shift(_ id: Mix.ID, by places: Int) {
        guard let from = mixes.firstIndex(where: { $0.id == id }), mixes.indices.contains(from + places) else { return }
        var all = mixes
        all.insert(all.remove(at: from), at: from + places)
        apply(all)
        facing = from + places
    }

    func move(_ row: Mix.Row.ID, before next: Mix.Row.ID?, in id: Mix.ID) { change(id) { $0.move(row, before: next) } }

    func remove(_ row: Mix.Row.ID, from id: Mix.ID) {
        guard let place = mix(id)?.rows.firstIndex(where: { $0.id == row }), let track = mix(id)?.tracks[place] else { return }
        change(id) { $0.tracks.remove(at: place) }
        undo.offer("Removed \(index[track]?.track.title ?? "track")") { [weak self] in
            self?.change(id) { $0.tracks.insert(track, at: min(place, $0.tracks.count)) }
        }
    }

    func delete(_ id: Mix.ID) {
        guard let place = mixes.firstIndex(where: { $0.id == id }) else { return }
        let mix = mixes[place]
        apply(mixes.filter { $0.id != id })
        undo.offer("Deleted \(mix.title)") { [weak self] in
            guard let self else { return }
            var all = mixes
            all.insert(mix, at: min(place, all.count))
            apply(all)
            facing = min(place, all.count - 1)
        }
    }

    // MARK: Inside

    private func change(_ id: Mix.ID, _ edit: (inout Mix) -> Void) {
        var all = mixes
        guard let place = all.firstIndex(where: { $0.id == id }) else { return }
        edit(&all[place])
        show(all)
        onChange(index.press(all[place]))
        save()
    }

    private func apply(_ mixes: [Mix]) {
        show(mixes)
        save()
    }

    private func show(_ mixes: [Mix]) {
        state = mixes.isEmpty ? .empty : .loaded(mixes)
        facing = min(max(facing, 0), max(mixes.count - 1, 0))
    }

    /// Writes down the mixes as they are now. Also what trying again does.
    func save() {
        let mixes = mixes, before = saving
        saving = Task { [repository] in
            await before?.value
            do {
                try await repository.update { $0.mixes = mixes }
                isUnsaved = false
            } catch { isUnsaved = true }
        }
    }

    /// Waits until everything asked for so far has been written.
    func settled() async { await saving?.value }
}
