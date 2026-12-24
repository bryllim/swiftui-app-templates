import CoreGraphics
import Foundation
import simd

/// Everything needed to draw one moment.
public struct SkyFrame: @unchecked Sendable {
    public let moment: SkyMoment
    public let sky: CGImage?
    public let cloud: CGImage?
    /// The same cloud a few minutes on, to fade to and from while nothing else moves.
    public let later: CGImage?
    /// Lightning inside the cloud, to be laid over it at whatever strength the storm has.
    public let glow: CGImage?
    public let front: CGImage?
    public let shade: Shade
    /// Whether every cloud in it is a finished one rather than a quick sketch.
    public let isFinal: Bool
}

/// Makes clouds in the background and prints frames on demand.
///
/// Printing takes a few thousandths of a second, so it can follow a finger. Making a cloud takes far longer, so it is
/// done apart, on the graphics chip where there is one: until a cloud is ready a rough one stands in, and the frame
/// printed after it arrives uses the real one. A drag never waits for the slow part.
public actor SkyStudio {
    /// Most clouds held in memory. Each is about 9 MB; the rest wait on disk, a few hundredths of a second away.
    static let held = 3

    struct Key: Hashable, Sendable {
        let kind: CloudKind
        let evolved: Bool
    }

    private let store: PlateStore
    private var plates: [Key: CloudPlate] = [:]
    /// Rough clouds at their own small size, a few hundred kilobytes each.
    private var sketches: [CloudKind: CloudPlate] = [:]
    /// The one or two sketches on show, stretched to full size; the latest last.
    private var stretched: [CloudPlate] = []
    /// Finished clouds, least recently used first.
    private var order: [Key] = []
    /// Clouds still to be made, the next one first, and the one being made. Only one is ever made at a time.
    private var waiting: [Key] = []
    private var making: Key?
    private var press: CloudPress?
    private var warming: Task<CloudPress?, Never>?
    private let usesChip: Bool
    private let queue = DispatchQueue(label: "cirrus.clouds", qos: .utility)
    private var listeners: [UUID: AsyncStream<CloudKind>.Continuation] = [:]

    /// - Parameter usesChip: False makes every cloud on the processor, to test the way that is only there in case.
    public init(store: PlateStore, usesChip: Bool = true) {
        self.store = store
        self.usesChip = usesChip
    }

    /// Says which kind of cloud has just been finished, each time one is.
    public func arrivals() -> AsyncStream<CloudKind> {
        let id = UUID(), (stream, continuation) = AsyncStream.makeStream(of: CloudKind.self)
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in Task { await self?.forget(id) } }
        return stream
    }

    private func forget(_ id: UUID) { listeners[id] = nil }

    // MARK: Frames

    /// `resting` adds the second picture of the cloud, which is only worth printing when time is standing still.
    public func frame(_ moment: SkyMoment, window: CGSize, drop: CGFloat = 0, resting: Bool) async -> SkyFrame {
        var parts: [(plate: CloudPlate, amount: Float)] = []
        for part in moment.clouds { await parts.append((plate(for: part.kind), part.amount)) }
        let isFinal = moment.clouds.allSatisfy { plates[Key(kind: $0.kind, evolved: false)] != nil }
        var later: [(plate: CloudPlate, amount: Float)]?
        if resting, isFinal, let main = moment.clouds.max(by: { $0.amount < $1.amount }), let next = finished(Key(kind: main.kind, evolved: true)) {
            later = zip(moment.clouds, parts).map { ($0.kind == main.kind ? next : $1.plate, $1.amount) }
        }
        // Sixty of these can be made in a second, so what each one used is let go before the next.
        return autoreleasepool { Self.print(moment, window: window, drop: drop, parts: parts, later: later, isFinal: isFinal) }
    }

    private static func print(_ moment: SkyMoment, window: CGSize, drop: CGFloat, parts: [(plate: CloudPlate, amount: Float)], later: [(plate: CloudPlate, amount: Float)]?, isFinal: Bool) -> SkyFrame {
        let light = Daylight(moment)
        let sky = SkyPainter(light: light).paint(), front = FrontPainter(light: light).paint()
        let printer = CloudPrinter(light: light), cloud = printer.print(parts), size = parts.first?.plate
        let glow = parts.first { $0.plate.isLit }.flatMap { printer.glow($0.plate, amount: $0.amount) }

        var shade = Shade([Float](repeating: 0, count: Shade.columns * Shade.rows))
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        shade.cover(with: sky, width: SkyPainter.width, height: SkyPainter.height, place: whole)
        if let cloud, let size { shade.cover(with: cloud, width: size.width, height: size.height, place: Outlook.cloud(in: window, drop: drop)) }
        if let front { shade.cover(with: front, width: FrontPainter.width, height: FrontPainter.height, place: whole) }

        func picture(_ pixels: Pixels?) -> CGImage? {
            guard let pixels, let size else { return nil }
            return Pictures.image(pixels, width: size.width, height: size.height, opaque: false)
        }
        return SkyFrame(moment: moment, sky: Pictures.image(sky, width: SkyPainter.width, height: SkyPainter.height, opaque: true),
                        cloud: picture(cloud), later: picture(later.flatMap(printer.print)), glow: picture(glow),
                        front: front.flatMap { Pictures.image($0, width: FrontPainter.width, height: FrontPainter.height, opaque: false) },
                        shade: shade, isFinal: isFinal)
    }

    // MARK: Clouds

    /// The finished cloud if there is one, or a sketch while it is being made.
    func plate(for kind: CloudKind) async -> CloudPlate {
        if let plate = finished(Key(kind: kind, evolved: false)) { return plate }
        if let ready = stretched.first(where: { $0.kind == kind }) { return ready }
        let large = await sketch(for: kind).enlarged()
        stretched = stretched.suffix(1) + [large]
        return large
    }

    func sketch(for kind: CloudKind) async -> CloudPlate {
        if let sketch = sketches[kind] { return sketch }
        // The very first cloud does not wait for the chip to be ready.
        let quick = try? await press?.make(kind, finish: .quick, evolved: 0)
        let sketch = quick ?? CloudPlate.make(kind, finish: .quick)
        sketches[kind] = sketch
        return sketch
    }

    /// Readies the graphics chip once; everyone who asks shares the same wait.
    private func chip() async -> CloudPress? {
        guard usesChip else { return nil }
        if let press { return press }
        let task = warming ?? Task.detached(priority: .userInitiated) { await CloudPress() }
        warming = task
        press = await task.value
        return press
    }

    private func finished(_ key: Key) -> CloudPlate? {
        if let plate = plates[key] {
            order.removeAll { $0 == key }
            order.append(key)
            return plate
        }
        if let kept = store.load(key.kind, evolved: key.evolved) {
            keep(kept, key)
            return kept
        }
        make(key, isWanted: !key.evolved)
        return nil
    }

    /// Gets clouds onto disk before they are needed, such as the ones in the days ahead.
    public func prepare(_ kinds: [CloudKind]) {
        for kind in kinds where !store.has(kind, evolved: false) { make(Key(kind: kind, evolved: false), isWanted: false) }
    }

    /// A cloud that is on screen as a sketch goes ahead of any being made for later.
    private func make(_ key: Key, isWanted: Bool) {
        guard plates[key] == nil, making != key else { return }
        if isWanted {
            waiting.removeAll { $0 == key }
            waiting.insert(key, at: 0)
        } else if !waiting.contains(key) {
            waiting.append(key)
        }
        next(isUrgent: isWanted)
    }

    private func next(isUrgent: Bool) {
        guard making == nil, !waiting.isEmpty else { return }
        let key = waiting.removeFirst()
        making = key
        Task(priority: isUrgent ? .userInitiated : .utility) {
            let plate = await build(key, isUrgent: isUrgent)
            Task.detached(priority: .utility) { [store] in store.save(plate, evolved: key.evolved) }
            making = nil
            keep(plate, key)
            listeners.values.forEach { $0.yield(key.kind) }
            next(isUrgent: false)
        }
    }

    private func build(_ key: Key, isUrgent: Bool) async -> CloudPlate {
        let evolved: Float = key.evolved ? 0.16 : 0
        if let chip = await chip(), let plate = try? await chip.make(key.kind, finish: .full, evolved: evolved) { return plate }
        return await withCheckedContinuation { done in
            queue.async(qos: isUrgent ? .userInitiated : .utility, flags: .enforceQoS) {
                done.resume(returning: CloudPlate.make(key.kind, finish: .full, evolved: evolved))
            }
        }
    }

    private func keep(_ plate: CloudPlate, _ key: Key) {
        plates[key] = plate
        order.append(key)
        if !key.evolved { stretched.removeAll { $0.kind == key.kind } }
        while order.count > Self.held { plates[order.removeFirst()] = nil }
    }

    /// Lets go of everything that can be read back, when the system asks for memory.
    public func trim() {
        guard let last = order.last else { return }
        plates = plates.filter { $0.key == last }
        order = [last]
        (sketches, stretched) = ([:], [])
    }
}
