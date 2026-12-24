import Foundation

/// Cards read from pasted text: a word and its meaning on each line, with an example after them if there is one.
///
/// Whatever parts the columns is worked out from the text itself, so that a selection from a spreadsheet, a file of
/// comma separated values and a list typed by hand can all be pasted as they are.
struct PastedCards: Hashable, Sendable {
    struct Row: Hashable, Sendable, Identifiable {
        /// The line it came from, counted from one.
        var id: Int
        var front: String
        var back: String
        var example: String?
    }

    struct Skipped: Hashable, Sendable, Identifiable {
        enum Reason: Hashable, Sendable { case noMeaning, repeated }
        var id: Int
        var text: String
        var reason: Reason
    }

    private(set) var rows: [Row] = []
    private(set) var skipped: [Skipped] = []

    /// - Parameter existing: the words a deck already has. They are left out rather than doubled.
    init(_ text: String, existing: some Sequence<String> = EmptyCollection()) {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
            .map { (number: $0.offset + 1, text: $0.element.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.text.isEmpty }
        let separator = Self.separator(in: lines.map(\.text))
        var seen = Set(existing.map(Self.key))
        for line in lines {
            let columns = separator.map { Self.columns(of: line.text, at: $0) } ?? [line.text]
            guard columns.count > 1, !columns[0].isEmpty, !columns[1].isEmpty else {
                skipped.append(Skipped(id: line.number, text: line.text, reason: .noMeaning))
                continue
            }
            guard seen.insert(Self.key(columns[0])).inserted else {
                skipped.append(Skipped(id: line.number, text: columns[0], reason: .repeated))
                continue
            }
            rows.append(Row(id: line.number, front: columns[0], back: columns[1], example: columns.count > 2 && !columns[2].isEmpty ? columns[2] : nil))
        }
    }

    static func key(_ word: String) -> String {
        word.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The mark that parts the most lines. They are tried from the least likely to turn up inside an answer to the most.
    private static func separator(in lines: [String]) -> String? {
        let counts = ["\t", ";", " = ", " – ", " — ", " - ", ","].map { mark in (mark, lines.count { columns(of: $0, at: mark).count > 1 }) }
        let most = counts.map(\.1).max() ?? 0
        return most == 0 ? nil : counts.first { $0.1 == most }?.0
    }

    /// Splits a line, leaving alone any mark inside double quotes.
    private static func columns(of line: String, at mark: String) -> [String] {
        var columns: [String] = [], current = "", isQuoted = false, rest = line[...]
        while let next = rest.first {
            if next == "\"", isQuoted || current.trimmingCharacters(in: .whitespaces).isEmpty {
                let isDoubled = isQuoted && rest.dropFirst().first == "\""
                // Two quotes together stand for one that is part of the text.
                if isDoubled { current.append("\"") } else { isQuoted.toggle() }
                rest = rest.dropFirst(isDoubled ? 2 : 1)
            } else if !isQuoted, rest.hasPrefix(mark) {
                columns.append(current)
                current = ""
                rest = rest.dropFirst(mark.count)
            } else {
                current.append(next)
                rest = rest.dropFirst()
            }
        }
        // A quote that is never closed was only a quote.
        if isQuoted { return line.components(separatedBy: mark).map { $0.trimmingCharacters(in: .whitespaces) } }
        return (columns + [current]).map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
