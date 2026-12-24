import Foundation
import SkyEngine

/// The one place that decides which storage, weather and clock the app runs on.
@MainActor
final class AppEnvironment {
    let repository: any AtlasRepository
    let time: any TimeSource
    let router = Router()
    let haptics = Haptics()
    let studio: SkyStudio
    let sky: SkyConductor
    let home: HomeViewModel
    let places: PlacesViewModel
    let search: SearchViewModel
    let settings: SettingsViewModel

    init(repository: any AtlasRepository, provider: any ForecastProvider, cities: any CityCatalogue = CityList(), time: any TimeSource, plates: PlateStore = .standard()) {
        self.repository = repository
        self.time = time
        studio = SkyStudio(store: plates)
        sky = SkyConductor(studio: studio)
        home = HomeViewModel(repository: repository, provider: provider, time: time)
        places = PlacesViewModel(repository: repository, provider: provider, time: time)
        search = SearchViewModel(catalogue: cities, repository: repository, time: time)
        settings = SettingsViewModel(repository: repository, provider: provider, time: time)
        // Whoever changes the atlas says so, and whoever shows it reads it again.
        // Nobody waits for that: a slow connection must not hold a page open.
        places.onChange = { [home] in Task { await home.load() } }
        let everywhere = { [home, places] in
            Task { await home.load() }
            Task { await places.load() }
        }
        search.onChange = { _ = everywhere() }
        settings.onChange = { _ = everywhere() }
    }

    /// The app as shipped. The weather is invented; swap the provider here to use real weather.
    static func live() -> AppEnvironment {
        let repository = FileAtlasRepository(folder: FileAtlasRepository.defaultFolder) { Atlas(places: SamplePlaces.all(on: Date())) }
        return AppEnvironment(repository: repository, provider: SampleForecastProvider(), time: SystemTime())
    }
}
