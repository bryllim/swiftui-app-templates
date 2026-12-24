import Foundation

/// Compares a typed answer with the right one, letter by letter.
///
/// Capitals, punctuation and stray spaces never count. A missing accent is forgiven but pointed out. Where a card
/// gives several answers ("to do, to make"), any one of them will do.
struct AnswerCheck: Hashable, Sendable {
    enum Verdict: Hashable, Sendable { case exact, accents, nearly, wrong }

    struct Letter: Hashable, Sendable {
        var character: Character
        /// Whether it was written, accent and all.
        var isRight: Bool
    }

    let given: String
    /// The answer that was meant, or the whole of it when none was, with each letter marked.
    let letters: [Letter]
    let verdict: Verdict

    var expected: String { String(letters.map(\.character)) }

    init(given: String, answer: String) {
        let written = Self.tidied(given)
        self.given = given.trimmingCharacters(in: .whitespacesAndNewlines)
        let tries = Self.alternatives(answer).map { Self.compare(written, with: $0) }
        guard let whole = tries.first, let best = tries.min(by: { $0.mistakes < $1.mistakes }), !written.isEmpty else {
            letters = answer.map { Letter(character: $0, isRight: false) }
            verdict = .wrong
            return
        }
        let length = best.letters.count
        // One slip in a word of some length, or two in a phrase, is spelling and not forgetting.
        let isClose = best.mistakes <= (length >= 9 ? 2 : length >= 4 ? 1 : 0)
        verdict = !isClose ? .wrong : best.mistakes > 0 ? .nearly : best.letters.allSatisfy(\.isRight) ? .exact : .accents
        letters = isClose ? best.letters : whole.letters
    }

    // MARK: What is compared

    /// Every answer the card would accept, as it is written on the card.
    private static func alternatives(_ answer: String) -> [String] {
        let whole = answer.trimmingCharacters(in: .whitespaces)
        let parts = whole.split(whereSeparator: { ",;/".contains($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let all = parts.count > 1 ? [whole] + parts : [whole]
        // "speak" is as good an answer as "to speak".
        return all + all.compactMap { text in
            ["to ", "the ", "a ", "an "].first { text.lowercased().hasPrefix($0) && text.count > $0.count }.map { String(text.dropFirst($0.count)) }
        }
    }

    private static func tidied(_ text: String) -> [Character] {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").filter { !$0.isIgnored }
    }

    private static func compare(_ given: [Character], with answer: String) -> (letters: [Letter], mistakes: Int) {
        let wanted = Array(answer)
        // The usual table of edit distances, walked backwards afterwards to see which letters were matched. Matching
        // letters is preferred without their accents, so that a missing accent is never mistaken for a missing letter.
        var cost = [[Int]](repeating: [Int](repeating: 0, count: wanted.count + 1), count: given.count + 1)
        for row in 0...given.count {
            for column in 0...wanted.count {
                guard row > 0 || column > 0 else { continue }
                var best = Int.max
                if row > 0 { best = cost[row - 1][column] + 1 }
                if column > 0 { best = min(best, cost[row][column - 1] + (wanted[column - 1].isIgnored ? 0 : 1)) }
                if row > 0, column > 0 { best = min(best, cost[row - 1][column - 1] + (given[row - 1].plain == wanted[column - 1].plain ? 0 : 1)) }
                cost[row][column] = best
            }
        }
        var letters: [Letter] = [], row = given.count, column = wanted.count
        while column > 0 {
            let letter = wanted[column - 1]
            if row > 0, cost[row][column] == cost[row - 1][column - 1] + (given[row - 1].plain == letter.plain ? 0 : 1) {
                letters.append(Letter(character: letter, isRight: given[row - 1].lowercased() == letter.lowercased()))
                (row, column) = (row - 1, column - 1)
            } else if cost[row][column] == cost[row][column - 1] + (letter.isIgnored ? 0 : 1) {
                letters.append(Letter(character: letter, isRight: letter.isIgnored))
                column -= 1
            } else {
                row -= 1
            }
        }
        return (letters.reversed(), cost[given.count][wanted.count])
    }
}

private extension Character {
    /// Punctuation says nothing about whether a word is known.
    var isIgnored: Bool { isPunctuation }

    /// Without its case or accent. Only for alphabets: in kana the marks change the sound, so か and が stay apart.
    var plain: String {
        guard let first = unicodeScalars.first, first.value < 0x2E80 else { return String(self) }
        return String(self).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

extension AnswerCheck {
    /// The grade offered first. The person has the last word.
    var suggestion: Grade {
        switch verdict {
        case .exact, .accents: .good
        case .nearly: .hard
        case .wrong: .again
        }
    }
}
