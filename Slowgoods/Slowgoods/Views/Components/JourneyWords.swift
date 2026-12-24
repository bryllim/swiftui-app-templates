import Foundation

/// What each stop is called. Collecting has its own words.
extension OrderJourney {
    func name(of stage: Stage) -> String {
        if method == .collect {
            return switch stage {
            case .placed: "Order placed"
            case .packed: "Packed"
            case .onTheWay: "At the workshop"
            case .nearby: "Nearly ready"
            case .arrived: "Ready to collect"
            }
        }
        return switch stage {
        case .placed: "Order placed"
        case .packed: "Packed"
        case .onTheWay: "On its way"
        case .nearby: "Out for delivery"
        case .arrived: "Delivered"
        }
    }

    func headline(for stage: Stage) -> String {
        if method == .collect {
            return switch stage {
            case .placed: "Order received"
            case .packed: "Packed"
            case .onTheWay: "At the workshop"
            case .nearby: "Nearly ready"
            case .arrived: "Ready to collect"
            }
        }
        return switch stage {
        case .placed: "Order received"
        case .packed: "Packed"
        case .onTheWay: "On its way"
        case .nearby: "Arriving today"
        case .arrived: "Delivered"
        }
    }
}

extension Date {
    /// "Tue 9 Dec"
    var dayText: String { formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
    /// "Tue 9 Dec, 15:00"
    var momentText: String { "\(dayText), \(formatted(date: .omitted, time: .shortened))" }
}

extension ClosedRange<Date> {
    var dayText: String {
        Calendar.current.isDate(lowerBound, inSameDayAs: upperBound) ? lowerBound.dayText : "\(lowerBound.dayText) to \(upperBound.dayText)"
    }
}
