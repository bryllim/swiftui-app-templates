import Foundation

enum TemperatureUnit: String, Codable, CaseIterable, Sendable {
    case celsius, fahrenheit

    func value(_ celsius: Double) -> Double { self == .celsius ? celsius : celsius * 9 / 5 + 32 }

    /// A whole number of degrees, never "-0".
    func degrees(_ celsius: Double) -> Int { Int(value(celsius).rounded()) }
}

enum WindUnit: String, Codable, CaseIterable, Sendable {
    case kilometresPerHour, milesPerHour, metresPerSecond, knots

    var symbol: String {
        switch self {
        case .metresPerSecond: "m/s"
        case .kilometresPerHour: "km/h"
        case .milesPerHour: "mph"
        case .knots: "knots"
        }
    }

    /// Said in full, for VoiceOver.
    var name: String {
        switch self {
        case .metresPerSecond: "metres a second"
        case .kilometresPerHour: "kilometres an hour"
        case .milesPerHour: "miles an hour"
        case .knots: "knots"
        }
    }

    func value(_ metresPerSecond: Double) -> Double {
        switch self {
        case .metresPerSecond: metresPerSecond
        case .kilometresPerHour: metresPerSecond * 3.6
        case .milesPerHour: metresPerSecond * 2.2369363
        case .knots: metresPerSecond * 1.9438445
        }
    }
}

enum PressureUnit: String, Codable, CaseIterable, Sendable {
    case hectopascals, inchesOfMercury

    func value(_ hectopascals: Double) -> Double { self == .hectopascals ? hectopascals : hectopascals * 0.0295299831 }
}

enum RainUnit: String, Codable, CaseIterable, Sendable {
    case millimetres, inches

    var symbol: String { self == .millimetres ? "mm" : "in" }

    func value(_ millimetres: Double) -> Double { self == .millimetres ? millimetres : millimetres / 25.4 }
}

struct Units: Codable, Equatable, Sendable {
    var temperature: TemperatureUnit
    var wind: WindUnit
    var pressure: PressureUnit
    var rain: RainUnit

    /// What people in a region expect. Britain mixes: Celsius outside, miles on the road.
    init(locale: Locale = .autoupdatingCurrent) {
        let system = locale.measurementSystem
        temperature = system == .us ? .fahrenheit : .celsius
        wind = system == .metric ? .kilometresPerHour : .milesPerHour
        pressure = system == .us ? .inchesOfMercury : .hectopascals
        rain = system == .us ? .inches : .millimetres
    }
}
