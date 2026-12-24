import LatheStudio

extension ObjectForm {
    /// Builds the object, in centimetres. Every finish of one form has the same parts in the same order,
    /// because they share one mesh.
    func prop(_ colours: Colourway) -> Prop {
        let (main, accent) = (colours.main, colours.accent)
        return switch self {
        case .shoulderVase: .shoulderVase(main, accent)
        case .moonJar: .moonJar(main, accent)
        case .mug: .mug(main, accent)
        case .bowl: .bowl(main, accent)
        case .jug: .jug(main, accent)
        case .plates: .plates(main, accent)
        case .teapot: .teapot(main, accent)
        case .carafe: .carafe(main, accent)
        case .kettle: .kettle(main, accent)
        case .casserole: .casserole(main, accent)
        case .pepperMill: .pepperMill(main, accent)
        case .canister: .canister(main, accent)
        case .domeLamp: .domeLamp(main, accent)
        case .linenLamp: .linenLamp(main, accent)
        case .candlesticks: .candlesticks(main, accent)
        case .paperLantern: .paperLantern(main, accent)
        case .stool: .stool(main, accent)
        case .clock: .clock(main, accent)
        case .hourglass: .hourglass(main, accent)
        case .floorCushion: .floorCushion(main, accent)
        case .rolledThrow: .rolledThrow(main, accent)
        case .potBrush: .potBrush(main, accent)
        case .soapBottle: .soapBottle(main, accent)
        case .wateringCan: .wateringCan(main, accent)
        }
    }

    /// How much of a full page the object takes, 1 being all of it inside the margins. Set by eye: a round jar
    /// that fills its frame looks far larger than a teapot that only touches it with a spout and a handle.
    var presence: Double {
        switch self {
        case .moonJar, .canister: 0.78
        case .mug: 0.76
        case .clock, .paperLantern: 0.82
        case .jug, .soapBottle, .hourglass: 0.86
        case .bowl, .plates, .floorCushion: 0.9
        case .shoulderVase, .pepperMill, .domeLamp, .carafe, .candlesticks, .potBrush: 0.92
        case .stool, .rolledThrow: 0.94
        case .teapot, .kettle, .casserole, .linenLamp, .wateringCan: 1
        }
    }

    /// The angle an object is shown at before anyone turns it.
    var displayYaw: Double {
        switch self {
        case .mug: 0.42
        case .jug, .teapot, .kettle, .wateringCan: 0.3
        case .clock: 0.42
        case .rolledThrow: 0.55
        case .candlesticks: 0.5
        case .stool: 0.35
        case .casserole: 0.25
        case .soapBottle: 0.5
        default: 0
        }
    }
}
