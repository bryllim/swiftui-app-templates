import Foundation
import Observation

@MainActor
@Observable
final class ProgressViewModel {
    private(set) var state: LoadState<[ExerciseHistory]> = .loading
    private(set) var preferences = Preferences()
    private(set) var selectedID: Exercise.ID?
    private(set) var metric: ProgressMetric = .estimatedMax
    private(set) var range: ProgressRange = .all
    /// The point under the finger. Nil shows the latest.
    private(set) var scrubbedIndex: Int?

    private let context: AppContext
    var now: Date { context.now() }
    var calendar: Calendar { context.calendar }

    init(context: AppContext) { self.context = context }

    var selected: ExerciseHistory? {
        guard let histories = state.value else { return nil }
        return histories.first { $0.id == selectedID } ?? histories.first
    }

    var points: [ProgressPoint] {
        guard let selected else { return [] }
        let all = selected.points(for: metric)
        guard let start = range.start(from: context.now(), calendar: context.calendar) else { return all }
        return all.filter { $0.date >= start }
    }

    var focused: ProgressPoint? {
        let points = points
        if let scrubbedIndex, points.indices.contains(scrubbedIndex) { return points[scrubbedIndex] }
        return points.last
    }

    /// Gain across the visible range, in kilograms.
    var change: Double? {
        guard let first = points.first, let focused, first.id != focused.id else { return nil }
        return focused.kilograms - first.kilograms
    }

    func load() async {
        if state.needsSkeleton { state = .loading }
        do {
            let sessions = try await context.repository.sessions()
            preferences = try await context.repository.preferences()
            let histories = ExerciseHistory.all(from: sessions)
            state = histories.isEmpty ? .empty : .loaded(histories)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    func select(_ id: Exercise.ID) {
        selectedID = id
        scrubbedIndex = nil
    }

    func show(_ metric: ProgressMetric) {
        self.metric = metric
        scrubbedIndex = nil
    }

    func show(_ range: ProgressRange) {
        self.range = range
        scrubbedIndex = nil
    }

    func scrub(to index: Int?) {
        let clamped = index.map { min(max($0, 0), max(points.count - 1, 0)) }
        if clamped != scrubbedIndex { scrubbedIndex = clamped }
    }
}
