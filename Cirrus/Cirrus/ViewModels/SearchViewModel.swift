import Foundation
import Observation

/// Finds a city to follow.
@MainActor
@Observable
final class SearchViewModel {
    /// The cities that match. Empty when nothing does.
    private(set) var state = LoadState<[Place]>.loading
    private(set) var followed: Set<Place.ID> = []
    private(set) var now: Date
    private(set) var notice: String?
    var query = "" { didSet { if query != oldValue { narrow() } } }

    private let catalogue: any CityCatalogue
    private let repository: any AtlasRepository
    private let time: any TimeSource
    private let locale: Locale
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var all: [(place: Place, words: [String])] = []

    init(catalogue: any CityCatalogue, repository: any AtlasRepository, time: any TimeSource, locale: Locale = .autoupdatingCurrent) {
        self.catalogue = catalogue
        self.repository = repository
        self.time = time
        self.locale = locale
        now = time.now
    }

    var count: Int { all.count }

    func load() async {
        now = time.now
        if state.value == nil { state = .loading }
        do {
            followed = Set(try await repository.atlas().places.map(\.id))
            if all.isEmpty { all = try await catalogue.cities().map { ($0, Self.plain($0.name + " " + $0.region).split(whereSeparator: { !$0.isLetter }).map(String.init)) } }
            narrow()
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    /// Every word typed has to begin some word of the city or its country. Cities whose own name begins that way come first.
    private func narrow() {
        guard !all.isEmpty else { return }
        let typed = Self.plain(query).split(whereSeparator: { !$0.isLetter }).map(String.init)
        guard !typed.isEmpty else {
            state = .loaded(all.map(\.place))
            return
        }
        let found = all.filter { city in typed.allSatisfy { word in city.words.contains { $0.hasPrefix(word) } } }.map(\.place)
        let first = typed.joined(separator: " ")
        let (named, others) = (found.filter { Self.plain($0.name).hasPrefix(first) }, found.filter { !Self.plain($0.name).hasPrefix(first) })
        state = found.isEmpty ? .empty : .loaded(named + others)
    }

    /// Without accents or capitals, so that "sao" finds São Paulo and "tromso" finds Tromsø.
    static func plain(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).replacingOccurrences(of: "ø", with: "o").replacingOccurrences(of: "ł", with: "l")
    }

    func clock(_ place: Place) -> String { Wording(zone: place.timeZone, locale: locale).clock(now) }

    /// Follows a city if it is not followed yet, and opens it. Says whether that was kept.
    func choose(_ place: Place) async -> Bool {
        do {
            try await repository.update { atlas in
                if !atlas.places.contains(where: { $0.id == place.id }) { atlas.places.append(place) }
                atlas.openID = place.id
            }
            followed.insert(place.id)
            notice = nil
            onChange()
            return true
        } catch {
            notice = "\(place.name) could not be added. Nothing else has changed."
            return false
        }
    }
}
