import Dispatch

/// Rows of a picture or slices of a volume, worked on by every free core at once.
enum Parallel {
    static func rows(_ count: Int, _ body: @Sendable (Int) -> Void) {
        DispatchQueue.concurrentPerform(iterations: count, execute: body)
    }

    /// Runs of rows, for work too light to hand out one row at a time.
    static func runs(_ count: Int, of size: Int, _ body: @Sendable (Range<Int>) -> Void) {
        let runs = (count + size - 1) / size
        guard runs > 1 else { return body(0..<count) }
        DispatchQueue.concurrentPerform(iterations: runs) { i in body(i * size..<min((i + 1) * size, count)) }
    }
}

/// Memory shared by threads that each write to their own part of it.
final class Store<Element: BitwiseCopyable>: @unchecked Sendable {
    let at: UnsafeMutablePointer<Element>
    let count: Int

    init(_ count: Int, _ value: Element) {
        self.count = count
        at = .allocate(capacity: count)
        at.initialize(repeating: value, count: count)
    }

    init(copying source: UnsafeRawPointer, count: Int) {
        self.count = count
        at = .allocate(capacity: count)
        at.initialize(from: source.assumingMemoryBound(to: Element.self), count: count)
    }

    subscript(i: Int) -> Element {
        get { at[i] }
        set { at[i] = newValue }
    }

    deinit { at.deallocate() }
}

/// Red, green, blue and alpha, 8 bits each.
typealias Pixels = Store<UInt8>
