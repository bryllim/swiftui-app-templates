import Foundation

enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell, dumbbell, kettlebell, machine, bodyweight

    /// The smallest jump the equipment in an ordinary gym allows: a pair of 1.25s on a bar, the next bell on a rack.
    func step(in unit: WeightUnit) -> Weight {
        switch (self, unit) {
        case (.barbell, .kilograms): Weight(2.5, .kilograms)
        case (.barbell, .pounds): Weight(5, .pounds)
        case (.dumbbell, .kilograms): Weight(2, .kilograms)
        case (.dumbbell, .pounds): Weight(5, .pounds)
        case (.kettlebell, .kilograms): Weight(4, .kilograms)
        case (.kettlebell, .pounds): Weight(5, .pounds)
        case (.machine, .kilograms): Weight(5, .kilograms)
        case (.machine, .pounds): Weight(10, .pounds)
        case (.bodyweight, .kilograms): Weight(2.5, .kilograms)
        case (.bodyweight, .pounds): Weight(5, .pounds)
        }
    }

    var name: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .kettlebell: "Kettlebell"
        case .machine: "Machine"
        case .bodyweight: "Bodyweight"
        }
    }
}

struct Exercise: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var name: String
    var equipment: Equipment

    static func custom(named name: String, equipment: Equipment) -> Exercise {
        Exercise(id: "custom-\(UUID().uuidString.lowercased())", name: name, equipment: equipment)
    }
}

extension Exercise {
    /// What the picker offers before anyone adds their own. Ids are permanent: logged sessions refer to them.
    static let library: [Exercise] = [
        Exercise(id: "back-squat", name: "Back squat", equipment: .barbell),
        Exercise(id: "front-squat", name: "Front squat", equipment: .barbell),
        Exercise(id: "deadlift", name: "Deadlift", equipment: .barbell),
        Exercise(id: "romanian-deadlift", name: "Romanian deadlift", equipment: .barbell),
        Exercise(id: "bench-press", name: "Bench press", equipment: .barbell),
        Exercise(id: "incline-dumbbell-press", name: "Incline dumbbell press", equipment: .dumbbell),
        Exercise(id: "overhead-press", name: "Overhead press", equipment: .barbell),
        Exercise(id: "push-press", name: "Push press", equipment: .barbell),
        Exercise(id: "power-clean", name: "Power clean", equipment: .barbell),
        Exercise(id: "barbell-row", name: "Barbell row", equipment: .barbell),
        Exercise(id: "one-arm-row", name: "One-arm dumbbell row", equipment: .dumbbell),
        Exercise(id: "pull-up", name: "Pull-up", equipment: .bodyweight),
        Exercise(id: "dip", name: "Dip", equipment: .bodyweight),
        Exercise(id: "push-up", name: "Push-up", equipment: .bodyweight),
        Exercise(id: "hip-thrust", name: "Hip thrust", equipment: .barbell),
        Exercise(id: "bulgarian-split-squat", name: "Bulgarian split squat", equipment: .dumbbell),
        Exercise(id: "leg-press", name: "Leg press", equipment: .machine),
        Exercise(id: "leg-curl", name: "Leg curl", equipment: .machine),
        Exercise(id: "calf-raise", name: "Standing calf raise", equipment: .machine),
        Exercise(id: "lat-pulldown", name: "Lat pulldown", equipment: .machine),
        Exercise(id: "hammer-curl", name: "Hammer curl", equipment: .dumbbell),
        Exercise(id: "kettlebell-swing", name: "Kettlebell swing", equipment: .kettlebell),
        Exercise(id: "goblet-squat", name: "Goblet squat", equipment: .kettlebell),
        Exercise(id: "turkish-get-up", name: "Turkish get-up", equipment: .kettlebell)
    ]
}
