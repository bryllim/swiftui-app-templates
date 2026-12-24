import SwiftUI

/// What was done in a session: a heading per lift, a line per set.
struct SetList: View {
    let report: SessionReport
    var selected: LoggedSet.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            ForEach(report.session.exercises) { entry in
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.exercise.name).type(.row).padding(.bottom, 8).accessibilityAddTraits(.isHeader)
                    ForEach(Array(entry.sets.enumerated()), id: \.element.id) { index, set in
                        SetRow(number: index + 1, set: set, records: report.records[set.id] ?? [], unit: report.preferences.unit)
                            .opacity(selected == nil || selected == set.id ? 1 : 0.4)
                    }
                }
            }
        }
    }
}

struct SetRow: View {
    let number: Int
    let set: LoggedSet
    let records: [RecordKind]
    let unit: WeightUnit
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(number)").type(.label).foregroundStyle(palette.inkSoft.color).frame(minWidth: 32, alignment: .leading)
            if set.weight.isZero {
                Text("\(set.reps)").type(.figure)
                Text(" reps").type(.label).foregroundStyle(palette.inkSoft.color)
            } else {
                Text(WeightFormat.number(set.weight, in: unit)).type(.figure)
                Text(" \(unit.symbol)").type(.label).foregroundStyle(palette.inkSoft.color)
                Text("  × \(set.reps)").type(.figure)
            }
            Spacer(minLength: 8)
            if !records.isEmpty {
                Circle().fill(Heat.color(0.62)).frame(width: 6, height: 6).padding(.trailing, 8).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
            }
            if let note { Text(note).type(.label).foregroundStyle((records.isEmpty ? palette.inkSoft : palette.ink).color) }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var note: String? {
        if !records.isEmpty { return "Record" }
        return set.madeTarget ? nil : "\(set.targetReps - set.reps) short"
    }

    private var spoken: String {
        let weight = set.weight.isZero ? "" : "\(WeightFormat.number(set.weight, in: unit)) \(unit.name.lowercased()), "
        return "Set \(number), " + weight + "\(set.reps) reps"
            + (set.madeTarget ? "" : ", \(set.targetReps - set.reps) short")
            + (records.isEmpty ? "" : ", record: " + records.map { $0.title.lowercased() }.joined(separator: ", "))
    }
}
