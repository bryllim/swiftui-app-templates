import Foundation

/// A sheet that is filled in, then saved.
@MainActor
protocol FormModel: EditingModel {
    var isNew: Bool { get }
    var canSave: Bool { get }
    /// Returns whether it was kept, so that a form that could not be saved stays open with everything in it.
    func save() async -> Bool
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Logbook {
    /// The open trip, or an error that says it has gone.
    @MainActor
    func open(_ desk: Desk) throws -> Trip {
        guard let trip = desk.trip(in: self) else { throw RepositoryError.tripMissing }
        return trip
    }
}
