import Foundation
import Observation

/// One followed place, with its weather as soon as that is known.
struct PlaceRow: Identifiable, Equatable {
    enum Weather: Equatable {
        case waiting
        case ready(Forecast)
        case failed
    }

    var place: Place
    var weather = Weather.waiting
    var isOpen = false

    var id: Place.ID { place.id }
    var forecast: Forecast? {
        if case .ready(let forecast) = weather { return forecast }
        return nil
    }
}

@MainActor
@Observable
final class PlacesViewModel {
    private(set) var state = LoadState<[PlaceRow]>.loading
    private(set) var units = Units()
    private(set) var now: Date
    /// The place taken away last, for as long as it can be brought back.
    private(set) var removed: Place?
    /// Said when a change could not be kept.
    private(set) var notice: String?
    var isArranging = false

    private let repository: any AtlasRepository
    private let provider: any ForecastProvider
    private let time: any TimeSource
    private let locale: Locale
    /// Tells the rest of the app that the places are no longer what they were.
    @ObservationIgnored var onChange: () -> Void = {}
    /// Leaves the way back open until the next change, for people who need longer to reach it.
    @ObservationIgnored var keepsUndo = false
    @ObservationIgnored private var removedIndex = 0
    @ObservationIgnored private var forgetting: Task<Void, Never>?

    static let undoLasts: Duration = .seconds(6)
    /// Weather older than this is fetched again when the page is opened.
    private static let fresh: TimeInterval = 1800

    init(repository: any AtlasRepository, provider: any ForecastProvider, time: any TimeSource, locale: Locale = .autoupdatingCurrent) {
        self.repository = repository
        self.provider = provider
        self.time = time
        self.locale = locale
        now = time.now
    }

    var rows: [PlaceRow] { state.value ?? [] }

    // MARK: Loading

    func load() async {
        now = time.now
        if state.value == nil { state = .loading }
        do {
            let atlas = try await repository.atlas()
            units = atlas.units
            show(atlas)
            await fetch()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    /// Lays the saved places out, keeping any weather that has already come.
    private func show(_ atlas: Atlas) {
        let known = Dictionary(rows.map { ($0.id, $0.weather) }, uniquingKeysWith: { first, _ in first })
        let open = atlas.open?.id
        let next = atlas.places.map { PlaceRow(place: $0, weather: known[$0.id] ?? .waiting, isOpen: $0.id == open) }
        state = next.isEmpty ? .empty : .loaded(next)
        if next.isEmpty { isArranging = false }
    }

    private func fetch() async {
        let provider = provider, now = now
        await withTaskGroup(of: (Place.ID, Forecast?).self) { group in
            for row in rows where row.forecast.map({ now.timeIntervalSince($0.updated) > Self.fresh }) ?? true {
                group.addTask { (row.id, try? await provider.forecast(for: row.place, now: now)) }
            }
            for await (id, forecast) in group where !Task.isCancelled {
                update(id) { row in
                    // Weather already on show stays there if newer weather does not come.
                    if let forecast { row.weather = .ready(forecast) } else if row.forecast == nil { row.weather = .failed }
                }
            }
        }
    }

    /// One place's weather again, after it failed.
    func retry(_ id: Place.ID) async {
        update(id) { $0.weather = .waiting }
        await fetch()
    }

    private func update(_ id: Place.ID, _ change: (inout PlaceRow) -> Void) {
        guard var rows = state.value, let index = rows.firstIndex(where: { $0.id == id }) else { return }
        change(&rows[index])
        state = .loaded(rows)
    }

    // MARK: Words

    func degrees(_ row: PlaceRow) -> Int? { row.forecast?.at(now).map { units.temperature.degrees($0.temperature) } }

    /// "4:20 pm" there.
    func clock(_ row: PlaceRow) -> String { Wording(zone: row.place.timeZone, locale: locale).clock(now) }

    func sentence(_ row: PlaceRow) -> String {
        switch row.weather {
        case .waiting: ""
        case .failed: "The weather did not arrive"
        case .ready(let forecast): Outline(forecast: forecast, wording: Wording(zone: row.place.timeZone, locale: locale)).sentence(at: now)
        }
    }

    // MARK: Changing

    /// Says whether it was kept.
    func open(_ id: Place.ID) async -> Bool {
        await save { $0.openID = id }
    }

    /// While a strip is being dragged only the screen changes; `keepOrder` saves where it was let go.
    func move(_ id: Place.ID, to index: Int) {
        guard var rows = state.value, let from = rows.firstIndex(where: { $0.id == id }) else { return }
        let row = rows.remove(at: from)
        rows.insert(row, at: min(max(index, 0), rows.count))
        state = .loaded(rows)
    }

    func keepOrder() async {
        let order = rows.map(\.id)
        await save { atlas in
            let place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
            atlas.places.sort { place[$0.id, default: .max] < place[$1.id, default: .max] }
        }
    }

    func nudge(_ id: Place.ID, by step: Int) async {
        guard let index = rows.firstIndex(where: { $0.id == id }), rows.indices.contains(index + step) else { return }
        move(id, to: index + step)
        await keepOrder()
    }

    @discardableResult
    func delete(_ id: Place.ID) async -> Bool {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return false }
        let row = rows[index]
        guard await save({ $0.places.removeAll { $0.id == id } }) else { return false }
        (removed, removedIndex) = (row.place, index)
        forgetting?.cancel()
        guard !keepsUndo else { return true }
        forgetting = Task { [weak self] in
            try? await Task.sleep(for: Self.undoLasts)
            if !Task.isCancelled { self?.removed = nil }
        }
        return true
    }

    /// Puts the last place back where it was. If it was the open one it still is, because only its absence hid that.
    func undo() async {
        guard let place = removed else { return }
        let index = removedIndex
        forgetting?.cancel()
        let isBack = await save { atlas in
            guard !atlas.places.contains(where: { $0.id == place.id }) else { return }
            atlas.places.insert(place, at: min(index, atlas.places.count))
        }
        guard isBack else { return }
        removed = nil
        await fetch()
    }

    @discardableResult
    private func save(_ change: @escaping @Sendable (inout Atlas) -> Void) async -> Bool {
        do {
            show(try await repository.update(change))
            notice = nil
            onChange()
            return true
        } catch {
            // The screen goes back to what is really stored.
            if let atlas = try? await repository.atlas() { show(atlas) }
            notice = "That could not be saved. Your places are as they were."
            return false
        }
    }
}
