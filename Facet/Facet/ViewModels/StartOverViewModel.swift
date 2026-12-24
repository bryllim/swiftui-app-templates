import Observation

/// Asks once before a damaged library is put aside.
@MainActor
@Observable
final class StartOverViewModel {
    private(set) var problem: LoadFailure?
    private let repository: any LibraryRepository
    private var isWorking = false

    init(repository: any LibraryRepository) { self.repository = repository }

    /// Whether there is a library to go on with: an empty one, or the old one if it opened after all.
    func startOver() async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            try await repository.startOver()
        } catch RepositoryError.stillReadable {
            return true
        } catch {
            problem = LoadFailure(error)
            return false
        }
        return true
    }
}
