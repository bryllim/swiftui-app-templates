import Foundation
import Testing
@testable import Vellum

@Suite("Room on the page")
struct PageRoomTests {
    @Test("One visible letter costs one, however it is typed", arguments: ["a", "e\u{301}", "🇵🇭", "👨‍👩‍👧‍👦", "नि", "각"])
    func graphemes(letter: String) {
        #expect(PageRoom(text: letter).used == 1)
        #expect(PageRoom(text: String(repeating: letter, count: 280)).remaining == 0)
    }

    @Test("Says nothing until the end is near")
    func notice() {
        #expect(PageRoom(used: 219).notice == nil)
        #expect(PageRoom(used: 220).notice == "60 left")
        #expect(PageRoom(used: 280).notice == "0 left" && !PageRoom(used: 280).isOverfull)
        #expect(PageRoom(used: 283).notice == "3 over" && PageRoom(used: 283).isOverfull)
    }
}

@Suite("Search")
struct SearchTests {
    private func matches(_ query: String, _ text: String) -> [String] {
        let folded = FoldedText(text)
        return PageFilter(query: query).words.flatMap { folded.ranges(of: $0) }.map { String(text[$0]) }
    }

    @Test("Accents, case and spelled-out letters all fold", arguments: [
        ("cafe", "The Café", "Café"), ("CAFÉ", "a cafe", "cafe"), ("zoe", "With Zoë.", "Zoë"),
        ("strasse", "Lange Straße", "Straße"), ("lodz", "Off to Łódź", "Łódź"), ("jalapeno", "jalapen\u{303}o", "jalapen\u{303}o"),
        ("don't", "I don’t", "don’t")
    ])
    func folding(query: String, text: String, found: String) {
        #expect(matches(query, text) == [found])
    }

    @Test("Turkish casing doesn't change with the device's locale")
    func dotlessI() { #expect(matches("istanbul", "ISTANBUL") == ["ISTANBUL"]) }

    @Test("Every occurrence is found, without overlaps")
    func repeats() { #expect(matches("ana", "banana, Ana") == ["ana", "Ana"]) }

    @Test("Words may be in any order and may be tags, but all must be there")
    func allWords() {
        let page = entry("Soup and a radio", tags: ["home"])
        let folded = FoldedText(page.text)
        #expect(PageFilter(query: "radio soup").admits(page, folded: folded))
        #expect(PageFilter(query: "soup home").admits(page, folded: folded))
        #expect(!PageFilter(query: "soup work").admits(page, folded: folded))
        #expect(PageFilter(query: "   ").isActive == false)
    }

    @Test("Moods widen, and combine with a tag to narrow")
    func moodsAndTags() {
        let page = entry("x", .calm, tags: ["home"])
        let folded = FoldedText(page.text)
        #expect(PageFilter(moods: [.calm, .low]).admits(page, folded: folded))
        #expect(!PageFilter(moods: [.low]).admits(page, folded: folded))
        #expect(!PageFilter(moods: [.calm], tag: "work").admits(page, folded: folded))
    }
}

@Suite("Cutting words short")
struct CutTests {
    private let long = "Mum rang to say she’d finally got the custard right. Forty minutes on eggs, and she has never been so pleased with anything in her life."

    @Test("A sheet cuts between words, and leaves words that fit alone") @MainActor
    func sheet() {
        let cut = WordCut.cut(long, to: 2, width: 300, style: .line, size: 21)
        #expect(cut.hasSuffix("…") && cut.count < long.count)
        let kept = cut.dropLast()
        #expect(long.hasPrefix(kept) && !(long.dropFirst(kept.count).first?.isLetter ?? true))
        #expect(WordCut.cut("Too much coffee.", to: 2, width: 300, style: .line, size: 21) == "Too much coffee.")
    }

    @Test("A result shows the words around the match, and still points at it")
    func excerpt() {
        let page = String(repeating: "one two three ", count: 12) + "needle " + String(repeating: "four five six ", count: 12)
        let excerpt = Excerpt(page, matches: page.ranges(of: "needle"))
        #expect(excerpt.text.hasPrefix("…") && excerpt.text.hasSuffix("…") && excerpt.text.count < 140)
        #expect(excerpt.matches.map { String(excerpt.text[$0]) } == ["needle"])
        #expect(Excerpt("Short", matches: []).text == "Short")
    }
}

@Suite("Spoken labels")
struct SpokenTests {
    @Test("Parts are separate sentences, and no full stop is doubled")
    func sentences() {
        #expect(Spoken.sentences("Today", "Calm", "Walking helped.", "2 more pages") == "Today. Calm. Walking helped. 2 more pages")
        #expect(Spoken.sentences("Today", "Did it help?", "1 more page") == "Today. Did it help? 1 more page")
        #expect(Spoken.sentences("Low", "She said “go.”", "1 more page") == "Low. She said “go.” 1 more page")
        #expect(Spoken.sentences("Unfinished page", nil, "  ") == "Unfinished page")
    }
}

@Suite("Tags and prompts")
struct TagAndPromptTests {
    @Test("Tags are tidied, and duplicates refused whatever their accents")
    func tags() {
        #expect(TagName.clean("  #Long   Walks, ") == "long walks")
        #expect(TagName.clean(" # ") == nil)
        #expect(TagName.add("CAFÉ", to: ["cafe"]) == ["cafe"])
        #expect(TagName.add("mum", to: ["work"]) == ["work", "mum"])
    }

    @Test("Ranking is by use, then alphabet")
    func ranking() {
        let entries = [entry(tags: ["b", "c"]), entry(tags: ["c"]), entry(tags: ["a"])]
        #expect(TagName.ranked(in: entries) == ["c", "a", "b"])
    }

    @Test("Swapping shows every question once before repeating")
    func deck() {
        let deck = PromptDeck()
        let day = LocalDay(year: 2026, month: 3, day: 10)
        let seen = (0..<deck.prompts.count).map { deck.prompt(for: day, swaps: $0) }
        #expect(Set(seen).count == deck.prompts.count)
        #expect(deck.prompt(for: day, swaps: 0) == deck.prompt(for: day, swaps: deck.prompts.count))
        #expect(deck.prompt(for: day, swaps: 0) != deck.prompt(for: day.adding(days: 1), swaps: 0))
        #expect(PromptDeck(prompts: []).prompt(for: day, swaps: 3).isEmpty)
    }
}
