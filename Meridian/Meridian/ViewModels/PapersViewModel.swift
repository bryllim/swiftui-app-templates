import Foundation
import Observation

struct PapersContent: Hashable, Sendable {
    var tripID: Trip.ID
    var trip: String
    var papers: [Paper]
    var ready: Readiness.Part { Readiness.Part(done: papers.count(where: \.isReady), total: papers.count) }
}

/// The documents to have in hand before leaving.
@MainActor
@Observable
final class PapersViewModel: EditingModel {
    var state = LoadState<PapersContent>.loading
    let desk: Desk
    var newTitle = ""

    init(desk: Desk) { self.desk = desk }

    func content(from logbook: Logbook) throws -> PapersContent? {
        let trip = try logbook.open(desk)
        return PapersContent(tripID: trip.id, trip: trip.name, papers: trip.papers)
    }

    func toggle(_ id: Paper.ID) async {
        await edit { trip in for index in trip.papers.indices where trip.papers[index].id == id { trip.papers[index].isReady.toggle() } }
    }

    func add() async {
        let title = newTitle.trimmed
        guard !title.isEmpty else { return }
        if await edit({ $0.papers.append(Paper(id: UUID(), title: title)) }) { newTitle = "" }
    }

    func remove(_ paper: Paper) async {
        guard let content = state.value, let index = content.papers.firstIndex(of: paper) else { return }
        let repository = desk.repository, id = content.tripID
        await perform(saying: "\(paper.title) removed", undo: {
            try await repository.update(id) { $0.papers.insert(paper, at: min(index, $0.papers.count)) }
        }, {
            try await repository.update(id) { $0.papers.removeAll { $0.id == paper.id } }
        })
    }

    @discardableResult
    private func edit(_ change: @escaping @Sendable (inout Trip) -> Void) async -> Bool {
        guard let content = state.value else { return false }
        return await perform { try await desk.repository.update(content.tripID, change) }
    }
}
