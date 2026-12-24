import Testing
@testable import Lacquer

struct QueueTests {
    private let names = ["a", "b", "c", "d", "e"]

    private func queue(at start: Int = 0) -> PlayQueue {
        var queue = PlayQueue()
        queue.play(names, startingAt: start)
        return queue
    }

    private func order(_ queue: PlayQueue) -> [String] { queue.items.map(\.track) }

    @Test func itGoesOnToTheEndAndStops() {
        var queue = queue(), heard = [queue.current?.track]
        while let next = queue.finish() { heard.append(next.track) }
        #expect(heard == names)
        #expect(queue.current?.track == "e", "it stays on the last one")
    }

    @Test func previousStopsAtTheFirstUnlessTheQueueGoesRound() {
        var queue = queue(at: 1)
        let toFirst = queue.back()?.track
        #expect(toFirst == "a")
        let beyond = queue.back()
        #expect(beyond == nil)
        queue.repeats = .all
        let round = queue.back()?.track
        #expect(round == "e")
        let again = queue.finish()?.track
        #expect(again == "a")
    }

    @Test func repeatingOneTrackHoldsItButDoesNotTrapYou() {
        var queue = queue(at: 2)
        queue.repeats = .one
        let held = queue.finish()?.track
        #expect(held == "c")
        #expect(queue.following?.track == "c")
        let skipped = queue.skip()?.track
        #expect(skipped == "d")
    }

    @Test(arguments: 1...40) func shufflingPlaysEverythingOnceAndNothingTwice(seed: UInt64) {
        var queue = queue(at: 2), dice = Dice(seed)
        queue.shuffle(using: &dice)
        #expect(queue.current?.track == "c", "what is playing goes on playing")
        var heard = ["c"]
        while let next = queue.finish() { heard.append(next.track) }
        #expect(heard.sorted() == names)
    }

    @Test func unshufflingRestoresTheOrderWithoutWhatWasTakenOut() throws {
        var queue = queue(at: 1), dice = Dice(7)
        queue.shuffle(using: &dice)
        let gone = try #require(queue.items.first { $0.track == "d" })
        queue.remove(gone.id)
        queue.add("f")
        queue.unshuffle()
        #expect(order(queue) == ["a", "b", "c", "e", "f"])
        #expect(queue.current?.track == "b")
    }

    @Test func playNextGoesStraightAfterThisOne() {
        var queue = queue(at: 1)
        queue.addNext("x")
        #expect(order(queue) == ["a", "b", "x", "c", "d", "e"])
        var empty = PlayQueue()
        empty.addNext("x")
        #expect(empty.current?.track == "x")
    }

    @Test func movingIsByNameAndLeavesWhatIsPlayingAlone() {
        var queue = queue(at: 1)
        let ids = queue.items.map(\.id)
        queue.move(ids[2], before: nil)
        #expect(order(queue) == ["a", "b", "d", "e", "c"])
        queue.move(ids[2], before: ids[3])
        #expect(order(queue) == names)
        #expect(queue.current?.track == "b")
        // What has been played, or is playing, can't be moved, and nothing can be put before it.
        queue.move(ids[0], before: nil)
        queue.move(ids[1], before: nil)
        #expect(order(queue) == names)
        queue.move(ids[4], before: ids[0])
        #expect(order(queue) == ["a", "b", "e", "c", "d"])
        #expect(queue.current?.track == "b")
    }

    @Test func puttingBackReturnsItToItsPlace() throws {
        for index in names.indices {
            var queue = queue(at: 1)
            let id = queue.items[index].id
            let removed = queue.remove(id), (item, place) = try #require(removed)
            #expect(queue.items.count == 4)
            queue.putBack(item, at: place)
            #expect(order(queue) == names)
            queue.putBack(item, at: place)
            #expect(queue.items.count == 5, "putting it back twice changes nothing")
        }
    }

    @Test func removingTheLastOneWhilePlayingItStepsBack() {
        var queue = queue(at: 4)
        queue.remove(queue.items[4].id)
        #expect(queue.current?.track == "d")
        for item in queue.items { queue.remove(item.id) }
        #expect(queue.current == nil && queue.isEmpty)
    }
}
