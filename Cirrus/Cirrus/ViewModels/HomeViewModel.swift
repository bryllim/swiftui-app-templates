import Foundation
import Observation

/// Everything one instant says, ready to be shown.
struct Reading: Equatable {
    var degrees: Int
    var sentence: String
    /// "4:20 pm".
    var clock: String
    /// "Friday, 25 December", or the day an hour away from now falls on.
    var day: String
    var conditions: Conditions
}

@MainActor
@Observable
final class HomeViewModel {
    private(set) var state = LoadState<Forecast>.loading
    private(set) var units = Units()
    /// Real time, moved along once a minute.
    private(set) var now: Date
    /// The time being looked at, or nil to stay with now.
    private(set) var chosen: Date?
    /// Set when the weather on show could not be renewed: how old it is.
    private(set) var staleness: String?
    /// The place a loading or failed screen is about.
    private(set) var place: Place?

    private let repository: any AtlasRepository
    private let provider: any ForecastProvider
    private let time: any TimeSource
    private let locale: Locale
    @ObservationIgnored private var outlines: (key: Int, text: String)?

    init(repository: any AtlasRepository, provider: any ForecastProvider, time: any TimeSource, locale: Locale = .autoupdatingCurrent) {
        self.repository = repository
        self.provider = provider
        self.time = time
        self.locale = locale
        now = time.now
    }

    var shown: Date { chosen ?? now }
    var isNow: Bool { chosen == nil }

    // MARK: Loading

    func load() async {
        now = time.now
        if state.value == nil { state = .loading }
        do {
            let atlas = try await repository.atlas()
            units = atlas.units
            guard let place = atlas.open else {
                (state, self.place) = (.empty, nil)
                return
            }
            if place.id != self.place?.id {
                // Another place has another sky: nothing of the last one is carried over, not even the hour.
                (state, chosen) = (.loading, nil)
            }
            self.place = place
            await fetch(place)
        } catch is CancellationError {
            return
        } catch {
            state = .failed(LoadFailure(error))
        }
    }

    /// Begins again with no places after the saved file turned out to be damaged. Says whether there is now something to
    /// show: a file that opens after all counts, and is shown.
    func startOver() async -> Bool {
        do {
            try await repository.startOver()
        } catch RepositoryError.stillReadable {
            // Someone tried again in the meantime and it worked, so there is nothing to begin again.
        } catch {
            return false
        }
        (state, place) = (.loading, nil)
        await load()
        return true
    }

    private func fetch(_ place: Place) async {
        do {
            let forecast = try await provider.forecast(for: place, now: time.now)
            await repository.keep(forecast)
            // Someone may have moved on to another place in the meantime.
            guard place.id == self.place?.id else { return }
            (state, staleness) = (.loaded(forecast), nil)
        } catch is CancellationError {
            return
        } catch {
            // Old weather, honestly labelled, is more use than none, as long as it still reaches today.
            let last = await repository.lastForecast(for: place.id)
            guard place.id == self.place?.id else { return }
            if let last, last.end > time.now {
                (state, staleness) = (.loaded(last), Wording.age(time.now.timeIntervalSince(last.updated)))
            } else {
                state = .failed(LoadFailure(error))
            }
        }
    }

    /// Keeps `now` true for as long as the screen is up, and the weather no older than half an hour.
    func follow() async {
        while !Task.isCancelled {
            now = time.now
            if let updated = state.value?.updated, now.timeIntervalSince(updated) > 1800 { await load() }
            let wait = 60 - now.timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
            try? await Task.sleep(for: .seconds(wait))
        }
    }

    // MARK: Travelling

    /// How far the ruler reaches.
    var range: ClosedRange<Date> {
        guard let forecast = state.value else { return now...now }
        return min(forecast.start, now)...max(forecast.end, now)
    }

    func travel(to date: Date) { chosen = min(max(date, range.lowerBound), range.upperBound) }

    /// Moves by whole hours, for people who step instead of dragging.
    func step(_ hours: Int) {
        let hour = (shown.timeIntervalSince1970 / 3600).rounded(hours > 0 ? .down : .up) * 3600
        travel(to: Date(timeIntervalSince1970: hour + Double(hours) * 3600))
    }

    func returnToNow() { chosen = nil }

    /// Goes to midday of a day, or back to now if that day is today.
    func visit(_ day: Date) {
        guard let calendar = state.value?.place.calendar else { return }
        if calendar.isDate(day, inSameDayAs: now) { return returnToNow() }
        travel(to: calendar.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
    }

    // MARK: Reading

    func wording(for place: Place) -> Wording { Wording(zone: place.timeZone, locale: locale) }

    func reading(at date: Date) -> Reading? {
        guard let forecast = state.value, let conditions = forecast.at(date) else { return nil }
        let wording = wording(for: forecast.place)
        return Reading(degrees: units.temperature.degrees(conditions.temperature), sentence: sentence(forecast, wording, at: date), clock: wording.clock(date),
                       day: isNow ? wording.day(date) : wording.relativeDay(date, now: now), conditions: conditions)
    }

    /// The sentence only changes every quarter of an hour, so a drag does not flicker between wordings.
    private func sentence(_ forecast: Forecast, _ wording: Wording, at date: Date) -> String {
        let quarter = Int(date.timeIntervalSince1970 / 900)
        let key = quarter ^ forecast.updated.hashValue ^ forecast.place.id.hashValue
        if let outlines, outlines.key == key { return outlines.text }
        let text = Outline(forecast: forecast, wording: wording).sentence(at: Date(timeIntervalSince1970: Double(quarter) * 900))
        outlines = (key, text)
        return text
    }
}
