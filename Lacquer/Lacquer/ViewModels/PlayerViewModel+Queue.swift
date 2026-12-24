import Foundation

/// What comes next, and when to stop.
extension PlayerViewModel {
    // MARK: Order

    func toggleShuffle() {
        if queue.isShuffled { queue.unshuffle() } else {
            var random = SystemRandomNumberGenerator()
            queue.shuffle(using: &random)
        }
        reordered()
    }

    /// Off, then the whole queue, then this track, then off again.
    func cycleRepeat() {
        queue.repeats = switch queue.repeats {
        case .off: .all
        case .all: .one
        case .one: .off
        }
        reordered()
    }

    func jump(to id: PlayQueue.Item.ID) {
        guard queue.jump(to: id) != nil else { return }
        change(playing: true)
    }

    /// Moves a track that is still to come to just before another, or to the end.
    func move(_ id: PlayQueue.Item.ID, before next: PlayQueue.Item.ID?) {
        queue.move(id, before: next)
        reordered()
    }

    private func reordered() {
        prepareNext()
        save()
    }

    func addNext(_ track: Track.ID) { insert { $0.addNext(track) } }
    func addToQueue(_ track: Track.ID) { insert { $0.add(track) } }

    private func insert(_ change: (inout PlayQueue) -> Void) {
        let wasEmpty = queue.isEmpty
        change(&queue)
        // On an empty deck the first thing added is put on, with the needle up.
        if wasEmpty { self.change(playing: false) } else { reordered() }
    }

    func remove(_ id: PlayQueue.Item.ID) {
        guard id != queue.current?.id, let (item, place) = queue.remove(id) else { return }
        reordered()
        undo.offer("Removed \(index[item.track]?.track.title ?? "track")") { [weak self] in
            self?.queue.putBack(item, at: place)
            self?.reordered()
        }
    }

    // MARK: Sleep

    func setSleep(_ timer: SleepTimer?) {
        sleep = timer
        sleeping?.cancel()
        sleeping = nil
        guard case .at(let end) = timer else { return }
        sleeping = Task { [weak self, now] in
            try? await Task.sleep(for: .seconds(max(end.timeIntervalSince(now()), 0)))
            if !Task.isCancelled { self?.fallAsleep() }
        }
    }

    func setSleep(minutes: Int) { setSleep(.at(now().addingTimeInterval(Double(minutes) * 60))) }

    /// Whole minutes left, never less than one while any time is left.
    func sleepMinutes(at date: Date) -> Int? {
        guard case .at(let end) = sleep else { return nil }
        return max(Int((end.timeIntervalSince(date) / 60).rounded(.up)), 1)
    }

    private func fallAsleep() {
        setSleep(nil)
        pause()
    }
}
