import Foundation

/// What is playing, what came before and what comes next.
struct PlayQueue: Sendable, Hashable, Codable {
    /// One place in the queue. The same track can be in it twice, so places have their own identity.
    struct Item: Identifiable, Sendable, Hashable, Codable {
        var id: Int
        var track: Track.ID
    }

    enum Repeat: String, Sendable, Hashable, Codable, CaseIterable { case off, all, one }

    private(set) var items: [Item] = []
    /// Where we are in `items`. Nil when nothing has been chosen.
    private(set) var index: Int?
    var repeats = Repeat.off
    private(set) var isShuffled = false
    /// The order things were in before shuffling.
    private var original: [Item] = []
    private var nextID = 0

    var current: Item? { index.flatMap { items.indices.contains($0) ? items[$0] : nil } }
    var upcoming: ArraySlice<Item> { index.map { items[min($0 + 1, items.count)...] } ?? items[...] }
    var isEmpty: Bool { items.isEmpty }

    /// Replaces everything and starts at one of them.
    mutating func play(_ tracks: [Track.ID], startingAt start: Int = 0) {
        items = tracks.map { track in
            defer { nextID += 1 }
            return Item(id: nextID, track: track)
        }
        index = items.isEmpty ? nil : min(max(start, 0), items.count - 1)
        (original, isShuffled) = ([], false)
    }

    mutating func add(_ track: Track.ID) {
        let item = Item(id: nextID, track: track)
        nextID += 1
        items.append(item)
        if isShuffled { original.append(item) }
        if index == nil { index = 0 }
    }

    /// Puts one straight after what is playing.
    mutating func addNext(_ track: Track.ID) {
        add(track)
        if let index, items.count > 1 { items.insert(items.removeLast(), at: index + 1) }
    }

    /// Moves on when a track has finished. Nil means there is nothing more to play.
    mutating func finish() -> Item? {
        repeats == .one ? current : advance()
    }

    /// Moves on because somebody asked. Repeating one track does not hold them there.
    mutating func skip() -> Item? { advance() }

    private mutating func advance() -> Item? {
        guard let index else { return nil }
        if index + 1 < items.count { self.index = index + 1; return current }
        guard repeats == .all, !items.isEmpty else { return nil }
        self.index = 0
        return current
    }

    /// What `finish` would move to, without moving, so it can be got ready.
    var following: Item? {
        var copy = self
        return copy.finish()
    }

    /// Goes to the one before. At the first there is nowhere to go, unless the queue goes round.
    mutating func back() -> Item? {
        guard let index else { return nil }
        if index > 0 { self.index = index - 1; return current }
        if repeats == .all, !items.isEmpty { self.index = items.count - 1; return current }
        return nil
    }

    mutating func jump(to id: Item.ID) -> Item? {
        guard let place = items.firstIndex(where: { $0.id == id }) else { return nil }
        index = place
        return current
    }

    /// Goes to a track wherever it is in the queue, preferring the nearest place ahead.
    mutating func jump(toTrack track: Track.ID) -> Item? {
        let ahead = items.indices.first { $0 >= (index ?? 0) && items[$0].track == track }
        guard let place = ahead ?? items.firstIndex(where: { $0.track == track }) else { return nil }
        index = place
        return current
    }

    // MARK: Order

    /// Everything still to come is dealt out like cards, so nothing is heard twice before everything has been heard once.
    mutating func shuffle(using random: inout some RandomNumberGenerator) {
        guard !isShuffled, let current else { return }
        original = items
        var rest = items
        rest.removeAll { $0.id == current.id }
        rest.shuffle(using: &random)
        items = [current] + rest
        index = 0
        isShuffled = true
    }

    /// Back to the original order, still on the same track.
    mutating func unshuffle() {
        guard isShuffled else { return }
        let here = current?.id
        // Whatever was taken out while shuffled stays out.
        let kept = Set(items.map(\.id))
        items = original.filter { kept.contains($0.id) }
        index = items.firstIndex { $0.id == here } ?? (items.isEmpty ? nil : 0)
        (original, isShuffled) = ([], false)
    }

    /// Moves one that is still to come so that it is just before another, or last of all. By name and not by place, because the
    /// queue may have moved on while a finger was holding the row.
    mutating func move(_ id: Item.ID, before next: Item.ID?) {
        let first = (index ?? -1) + 1
        guard id != next, let from = items.firstIndex(where: { $0.id == id }), from >= first else { return }
        let item = items.remove(at: from), place = next.map { next in items.firstIndex { $0.id == next } ?? from } ?? items.count
        items.insert(item, at: max(place, first))
    }

    /// Takes one out. Taking out the current one leaves us on whatever takes its place.
    @discardableResult
    mutating func remove(_ id: Item.ID) -> (item: Item, place: Int)? {
        guard let place = items.firstIndex(where: { $0.id == id }) else { return nil }
        let item = items.remove(at: place)
        original.removeAll { $0.id == id }
        guard let index else { return (item, place) }
        if items.isEmpty { self.index = nil } else if place < index || index >= items.count { self.index = index - 1 }
        return (item, place)
    }

    /// Undoes `remove`. What is playing stays what is playing, wherever things have moved to since.
    mutating func putBack(_ item: Item, at place: Int) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        let here = current?.id
        items.insert(item, at: min(place, items.count))
        if isShuffled { original.append(item) }
        index = here.flatMap { id in items.firstIndex { $0.id == id } } ?? 0
    }
}
