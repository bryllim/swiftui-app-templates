@testable import Facet
import Foundation
import Testing

struct AnswerCheckTests {
    typealias Case = (given: String, answer: String, verdict: AnswerCheck.Verdict)

    @Test(arguments: [
        ("volver", "volver", .exact), ("  Volver. ", "volver", .exact), ("speak", "to speak", .exact), ("to make", "to do, to make", .exact),
        ("cafe", "café", .accents), ("NINO", "niño", .accents),
        ("volber", "volver", .nearly), ("volvr", "volver", .nearly), ("caffe", "café", .nearly), ("se", "sé", .accents),
        ("ir", "ser", .wrong), ("ser", "ir", .wrong), ("", "volver", .wrong), ("...", "volver", .wrong), ("comer", "volver", .wrong),
        ("か", "が", .wrong), ("か", "か", .exact)
    ] as [Case])
    func judges(_ row: Case) {
        #expect(AnswerCheck(given: row.given, answer: row.answer).verdict == row.verdict, "\(row.given) for \(row.answer)")
    }

    @Test func pointsAtTheLetterThatWasOff() {
        let accent = AnswerCheck(given: "cafe", answer: "café")
        #expect(accent.expected == "café")
        #expect(accent.letters.map(\.isRight) == [true, true, true, false])
        #expect(AnswerCheck(given: "volber", answer: "volver").letters.filter { !$0.isRight }.map(\.character) == ["v"])
    }

    @Test func suggestsAGradeForEachVerdict() {
        #expect(AnswerCheck(given: "cafe", answer: "café").suggestion == .good)
        #expect(AnswerCheck(given: "volber", answer: "volver").suggestion == .hard)
        #expect(AnswerCheck(given: "comer", answer: "volver").suggestion == .again)
    }
}

struct PastedCardsTests {
    @Test(arguments: ["cantar\tto sing\nbailar\tto dance", "cantar, to sing\nbailar, to dance", "cantar;to sing\nbailar;to dance",
                      "cantar - to sing\nbailar - to dance", "cantar = to sing\r\nbailar = to dance", "\n cantar – to sing \n\nbailar – to dance\n"])
    func findsTheMarkBetweenColumns(text: String) {
        let found = PastedCards(text)
        #expect(found.rows.map(\.front) == ["cantar", "bailar"])
        #expect(found.rows.map(\.back) == ["to sing", "to dance"])
        #expect(found.skipped.isEmpty)
    }

    @Test func tabsWinOverCommasInsideAnAnswer() {
        let found = PastedCards("hacer\tto do, to make\nser\tto be, by nature\tSoy de Madrid.")
        #expect(found.rows.map(\.back) == ["to do, to make", "to be, by nature"])
        #expect(found.rows.last?.example == "Soy de Madrid.")
    }

    @Test func quotesKeepAColumnTogether() {
        let found = PastedCards("hacer,\"to do, to make\"\ndecir,\"to say \"\"so\"\"\"")
        #expect(found.rows.map(\.back) == ["to do, to make", "to say \"so\""])
        #expect(PastedCards("cinco,5\" wide").rows.first?.back == "5\" wide", "a lone quote is only a quote")
    }

    @Test func leavesOutWhatItCannotUseAndSaysWhy() {
        let found = PastedCards("Verbs\ncantar\tto sing\nHablar\tto speak\ncantar\tto sing again\n\tnothing", existing: ["hablar"])
        #expect(found.rows.map(\.id) == [2])
        #expect(found.skipped.map(\.reason) == [.noMeaning, .repeated, .repeated, .noMeaning])
        #expect(found.skipped.map(\.id) == [1, 3, 4, 5])
    }
}

struct LibraryTests {
    @Test func aDeletedDeckComesBackWhereItWas() throws {
        var library = Bench.samples
        let removed = try library.removeDeck(SampleLibrary.deckID(1))
        #expect(library.decks.count == Bench.samples.decks.count - 1)
        #expect(library.reviews == Bench.samples.reviews, "the time spent on it was still spent")
        try library.restore(removed)
        #expect(library == Bench.samples)
        try library.restore(removed)
        #expect(library == Bench.samples, "restoring twice does not double it")
    }

    @Test func aDeletedCardComesBackWhereItWas() throws {
        var library = Bench.samples
        let removed = try library.removeCard(SampleLibrary.cardID(0, 7), from: Bench.spanish)
        try library.restore(removed)
        #expect(library == Bench.samples)
        #expect(throws: RepositoryError.cardMissing) { try library.removeCard(UUID(), from: Bench.spanish) }
        #expect(throws: RepositoryError.deckMissing) { try library.removeDeck(UUID()) }
    }

    @Test func arrangingKeepsADeckMadeMeanwhile() {
        var library = Bench.samples
        let order = Array(library.decks.map(\.id).reversed()), late = Bench.deck(["uno"])
        library.decks.append(late)
        library.arrange(order)
        #expect(library.decks.map(\.id) == order + [late.id])
    }

    @Test func aWordIsKnownAfterThreeWeeksAndCanBeLost() {
        var card = Card(front: "ser", back: "to be")
        #expect(!card.isKnown && card.strength == 0)
        (card.stage, card.memory) = (.review(due: Bench.today), Memory(stability: 20.9, difficulty: 5))
        #expect(!card.isKnown && card.strength < 1)
        card.memory?.stability = 21
        #expect(card.isKnown && card.strength == 1)
        #expect(!Scheduler().answer(card, .again, at: Bench.time.now, clock: Bench.clock).isKnown)
    }

    @Test func searchIgnoresCaseAndAccents() {
        let card = Card(front: "Niño", back: "child", note: "Plural niños")
        #expect(card.contains("nino") && card.contains("CHILD") && card.contains("plural"))
        #expect(!card.contains("zebra"))
    }
}

struct MemoryCurveTests {
    @Test func countsWhatIsRememberedAndFallsWhenYouStop() {
        let curve = MemoryCurve(Bench.samples, today: Bench.today)
        #expect(curve.words.count == 61 && curve.first == Bench.today - 30)
        let cards = Bench.samples.decks.flatMap(\.cards)
        #expect(curve.now > 0 && curve.now <= Double(cards.count))
        #expect(curve.end < curve.now)
        let ahead = curve.words.dropFirst(30)
        #expect(zip(ahead, ahead.dropFirst()).allSatisfy { $0 > $1 }, "nothing is learned by waiting")
    }

    @Test func oneCardIsItsOwnChance() {
        var deck = Bench.deck(["ser"])
        let review = Review(card: deck.cards[0].id, deck: deck.id, day: Bench.today - 3, grade: .good, wasNew: true, seconds: 4)
        deck.cards[0].memory = Memory(first: .good)
        let curve = MemoryCurve(Library(decks: [deck], reviews: [review]), today: Bench.today)
        #expect(curve.words[26] == 0 && curve.words[27] == 1)
        #expect(abs(curve.now - Memory(first: .good).retrievability(after: 3)) < 1e-9)
    }

    @Test func aDeletedCardNoLongerCounts() {
        let review = Review(card: UUID(), deck: UUID(), day: Bench.today, grade: .good, wasNew: true, seconds: 90)
        let library = Library(decks: [Bench.deck(["ser"])], reviews: [review])
        #expect(MemoryCurve(library, today: Bench.today).now == 0)
        #expect(library.minutes(days: 2, today: Bench.today) == [0, 1.5], "though the time spent on it does")
    }
}

struct DayTests {
    @Test func theSmallHoursBelongToTheEveningBefore() {
        #expect(Bench.clock.day(at: Bench.at(Bench.today, hour: 3, minute: 59).now) == Bench.today - 1)
        #expect(Bench.clock.day(at: Bench.at(Bench.today, hour: 4).now) == Bench.today)
        #expect(DayClock(rolloverHour: 0, timeZone: Bench.zone).day(at: Bench.at(Bench.today, hour: 0).now) == Bench.today)
    }

    /// Clocks go forward at 2 am on 28 March 2027 in Madrid and back at 3 am on 31 October.
    @Test(arguments: [Day(2027, 3, 28), Day(2027, 10, 31)])
    func aDayWhenTheClocksChangeIsStillOneDay(day: Day) {
        #expect(Bench.clock.day(at: Bench.at(day, hour: 1).now) == day - 1)
        #expect(Bench.clock.day(at: Bench.at(day, hour: 5).now) == day)
        #expect(Bench.clock.day(at: Bench.at(day + 1, hour: 3).now) == day)
    }

    /// A review is due on a date and not at an instant, so flying west does not take it away again.
    @Test func reviewsAreDueOnTheDateWhereYouAre() {
        var card = Card(front: "ser", back: "to be")
        card.stage = .review(due: Bench.today)
        let morning = Bench.time.now, tokyo = DayClock(rolloverHour: 4, timeZone: TimeZone(identifier: "Asia/Tokyo")!)
        let honolulu = DayClock(rolloverHour: 4, timeZone: TimeZone(identifier: "Pacific/Honolulu")!)
        #expect(card.isDue(on: tokyo.day(at: morning), clock: tokyo))
        #expect(!card.isDue(on: honolulu.day(at: morning), clock: honolulu), "it is still the 23rd there")
        #expect(card.isDue(on: honolulu.day(at: morning.addingTimeInterval(86_400)), clock: honolulu))
    }

    @Test func datesSurviveBeingWrittenDown() throws {
        #expect(Day(isoString: "2026-12-24") == Bench.today && Bench.today.isoString == "2026-12-24")
        #expect(Day(isoString: "2026-02-31") == nil)
        #expect(Bench.today.weekday == .thursday)
        #expect(try JSONDecoder().decode([Day].self, from: JSONEncoder().encode([Bench.today])) == [Bench.today])
    }
}

struct RowSlotsTests {
    private let slots = RowSlots(heights: [100, 60, 100])

    @Test(arguments: [(0, 0, 0), (0, 29, 0), (0, 31, 1), (0, 109, 1), (0, 111, 2), (0, 900, 2), (2, 160, 2), (2, 129, 1), (2, 49, 0), (1, -300, 0)])
    func aRowLandsInTheNearestPlace(index: Int, top: Int, place: Int) {
        #expect(slots.destination(of: index, draggedTo: CGFloat(top)) == place)
    }
}

struct PaletteTests {
    /// 4.5:1 is what WCAG asks of text, and 3:1 of marks that carry meaning.
    @Test(arguments: [Palette.dark, .light])
    func everythingCanBeRead(palette: Palette) {
        for ground in [palette.ground, palette.raised, palette.faceShade, palette.faceLight] {
            #expect(palette.text.contrast(against: ground) >= 4.5)
            #expect(palette.textQuiet.over(ground).contrast(against: ground) >= 4.5)
        }
        #expect(palette.outline.over(palette.ground).contrast(against: palette.ground) >= 3)
        #expect(palette.onFill.contrast(against: palette.fill) >= 4.5)
        for sheet in [palette, palette.onSheet] {
            let disabled = sheet.hairline.over(sheet.ground)
            #expect(sheet.textQuiet.over(disabled).contrast(against: disabled) >= 4.5)
        }
    }
}

struct CardHistoryTests {
    private let clock = DayClock(rolloverHour: 4, timeZone: TimeZone(identifier: "Europe/Madrid") ?? .current)
    private let today = Day(2026, 12, 24)

    @Test(arguments: [(-3, "Due today."), (0, "Due today."), (1, "Due tomorrow."), (2, "Next in 2 days."), (28, "Next in 28 days."),
                      (30, "Next in 1 month."), (61, "Next in 2 months."), (365, "Next in 1 year.")])
    func saysWhenItComesBack(days: Int, ending: String) {
        var card = Card(front: "hablar", back: "to speak")
        (card.answers, card.stage) = (7, .review(due: today + days))
        #expect(Wording.history(card, today: today, clock: clock) == "Answered 7 times, never forgotten. \(ending)")
    }

    @Test func countsInWords() {
        var card = Card(front: "hablar", back: "to speak")
        #expect(Wording.history(card, today: today, clock: clock) == "Not answered yet.")
        (card.answers, card.stage) = (1, .learning(step: 0, due: FixedTime(today, hour: 9, timeZone: clock.timeZone).now))
        #expect(Wording.history(card, today: today, clock: clock) == "Answered once, never forgotten. Due today.")
        (card.answers, card.lapses) = (10, 2)
        #expect(Wording.history(card, today: today, clock: clock) == "Answered 10 times, forgotten twice. Due today.")
    }
}
