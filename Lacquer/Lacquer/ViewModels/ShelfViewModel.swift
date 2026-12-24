import Foundation
import Observation

/// The row of records, and which one is facing you.
@MainActor
@Observable
final class ShelfViewModel {
    private(set) var state = LoadState<[Album]>.loading
    /// The record facing you.
    var facing = 0 { didSet { if facing != oldValue { remember() } } }
    /// Shown as a plain list instead.
    var isList = false
    var search = ""

    @ObservationIgnored private let repository: any LibraryRepository
    /// Told about the records once they are known.
    @ObservationIgnored private let onLoaded: ([Album], Library) -> Void

    init(repository: any LibraryRepository, onLoaded: @escaping ([Album], Library) -> Void = { _, _ in }) {
        (self.repository, self.onLoaded) = (repository, onLoaded)
    }

    var albums: [Album] { state.value ?? [] }
    var current: Album? { albums.indices.contains(facing) ? albums[facing] : nil }

    /// What the list shows: titles, makers and tracks that contain the words typed.
    var found: [Album] {
        let words = search.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return albums }
        return albums.filter { album in
            ([album.title, album.artist] + album.tracks.map(\.title)).contains { $0.localizedStandardContains(words) }
        }
    }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let albums = try await repository.albums(), library = try await repository.library()
            guard !albums.isEmpty else { state = .empty; return }
            if let place = albums.firstIndex(where: { $0.id == library.facing }) { facing = place }
            facing = min(facing, albums.count - 1)
            state = .loaded(albums)
            onLoaded(albums, library)
            waiting?()
            waiting = nil
        } catch is CancellationError {
        } catch { state = .failed(LoadFailure(error)) }
    }

    /// Puts back every record that was taken off the shelf.
    func putBack() async {
        do {
            try await repository.update { $0.removed = [] }
            await load()
        } catch { state = .failed(LoadFailure(error)) }
    }

    /// Puts a damaged library aside and begins a new one. False if that could not be done, and then nothing has changed.
    func startOver() async -> Bool {
        do { try await repository.startOver() } catch LibraryFault.stillReadable {
            // It opens after all, so what was there is shown.
        } catch { return false }
        await load()
        return !state.isFailed
    }

    @ObservationIgnored private var waiting: (() -> Void)?

    /// Does something once, as soon as the records are here.
    func onceLoaded(_ action: @escaping () -> Void) { waiting = action }

    private func remember() {
        guard let id = current?.id else { return }
        Task { [repository] in _ = try? await repository.update { $0.facing = id } }
    }
}
