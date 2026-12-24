import Foundation
import Observation

/// What has been played lately.
@MainActor
@Observable
final class ListeningViewModel {
    private(set) var state = LoadState<ListeningMonth>.loading
    /// The disc that has been picked out of the stack.
    var picked: Album.ID?

    @ObservationIgnored private let repository: any LibraryRepository
    @ObservationIgnored private let now: () -> Date

    init(repository: any LibraryRepository, now: @escaping () -> Date = { Date() }) { (self.repository, self.now) = (repository, now) }

    var pickedDisc: ListeningMonth.Disc? { state.value?.discs.first { $0.id == picked } }

    func load() async {
        if state.value == nil { state = .loading }
        do {
            let albums = try await repository.albums(), library = try await repository.library()
            let month = ListeningMonth(library.plays, until: now(), index: TrackIndex(albums))
            state = month.discs.isEmpty ? .empty : .loaded(month)
            if pickedDisc == nil { picked = nil }
        } catch is CancellationError {
        } catch { state = .failed(LoadFailure(error)) }
    }

    func pick(_ id: Album.ID) { picked = picked == id ? nil : id }
}

extension Double {
    /// Seconds as "9 hr 12 min", for lengths nobody counts in seconds.
    var shortDuration: String {
        let minutes = Int((self / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(minutes % 60) min"
    }
}
