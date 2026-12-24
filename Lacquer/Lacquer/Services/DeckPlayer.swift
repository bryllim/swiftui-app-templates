import AVFoundation
import Bandroom
import os

/// Plays recordings through the phone's speaker.
///
/// The app never touches the sound directly. It leaves instructions in `line`, and the audio thread
/// collects them the next time it is asked for sound. Lifting, moving and lowering the needle, and every
/// change of speed, happen inside `Needle`, sample by sample, which is why nothing clicks.
@MainActor
final class DeckPlayer: RecordPlayer {
    var onEnd: (() -> Void)?
    var onInterruption: ((Interruption) -> Void)?

    private let engine = AVAudioEngine()
    private let line = DeckLine()
    private let room: RecordingRoom
    private var source: AVAudioSourceNode?
    /// The audio thread may still be reading the last reel for a moment after a change, so it is kept alive too.
    private var reels: [Reel] = []
    private var request = 0
    private var watch: Timer?
    private var observers: [any NSObjectProtocol] = []

    /// `isMuted` runs everything as usual with the last volume control at nothing, for trying the app where sound isn't welcome.
    init(room: RecordingRoom = .shared, isMuted: Bool = false) {
        self.room = room
        engine.mainMixerNode.outputVolume = isMuted ? 0 : 0.8
        listenForInterruptions()
    }

    /// How loud the last volume control is set.
    var volume: Float { engine.mainMixerNode.outputVolume }

    func cue(_ track: Track, at seconds: Double) async -> Bool {
        request += 1
        let mine = request
        line.setDown(false)
        guard let reel = await room.reel(for: track), mine == request else { return false }
        reels = Array((reels + [reel]).suffix(3))
        line.load(reel, at: seconds * sampleRate)
        return true
    }

    func prepare(_ track: Track) {
        Task(priority: .utility) { [room] in _ = await room.reel(for: track, priority: .utility) }
    }

    func groove(of track: Track) async -> [Float] { await room.envelope(of: track) }

    func play() throws {
        try start()
        line.setDown(true)
        watch?.invalidate()
        // The end of a track is noticed here. Tracks end in silence, so a twentieth of a second is soon enough.
        let watch = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        RunLoop.main.add(watch, forMode: .common)
        self.watch = watch
    }

    func pause() {
        line.setDown(false)
        watch?.invalidate()
        watch = nil
        // Let the needle come up before the engine stops, or stopping is itself a click.
        let mine = request
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            if watch == nil, mine == request { engine.pause() }
        }
    }

    func seek(to seconds: Double) { line.move(to: seconds * sampleRate) }
    func setSpeed(_ rate: Double) { line.setSpeed(rate) }
    func hold(at rate: Double?) { line.setHand(rate) }

    var seconds: Double { line.place(at: CACurrentMediaTime()) / sampleRate }

    private func look() {
        guard line.takeEnd() else { return }
        onEnd?()
    }

    private func start() throws {
        do {
            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            // Music somebody asked for, so it carries on with the screen locked. It never starts by itself.
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio)
            try session.setActive(true)
            #endif
            if source == nil { connect() }
            if !engine.isRunning { try engine.start() }
        } catch { throw PlayerFault.noSound }
    }

    private func connect() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        let source = Self.makeSource(line, format: format)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        self.source = source
    }

    /// Made outside the main actor, because the block runs on the audio thread.
    nonisolated private static func makeSource(_ line: DeckLine, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, count, buffers in
            let channels = UnsafeMutableAudioBufferListPointer(buffers)
            guard channels.count > 1, let left = channels[0].mData, let right = channels[1].mData else { return noErr }
            line.fill(left.assumingMemoryBound(to: Float.self), right.assumingMemoryBound(to: Float.self), count: Int(count))
            return noErr
        }
    }

    private func listenForInterruptions() {
        #if os(iOS)
        let centre = NotificationCenter.default
        observers.append(centre.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let kind = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            let options = AVAudioSession.InterruptionOptions(rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            MainActor.assumeIsolated { self?.onInterruption?(kind == .began ? .began : .ended(mayResume: options.contains(.shouldResume))) }
        })
        observers.append(centre.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            guard note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.onInterruption?(.unplugged) }
        })
        observers.append(centre.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            // The engine stops itself when the sound starts going somewhere else, and has to be asked to carry on.
            MainActor.assumeIsolated {
                guard let self, self.watch != nil, (try? self.start()) == nil else { return }
                self.onInterruption?(.began)
            }
        })
        #endif
    }
}

/// The one thing the app and the audio thread share.
///
/// The audio thread must never wait, so it only tries the lock. If the app is holding it, for well under a
/// microsecond, that round is played from the last instructions.
final class DeckLine: @unchecked Sendable {
    private struct Orders {
        var samples: UnsafePointer<Int16>?
        var frames = 0
        var reelNumber = 0
        var move: Double?
        var isDown = false
        var speed = 1.0
        var hand: Double?
        // Reported back.
        var place = 0.0
        var pace = 0.0
        var stamp = 0.0
        var hasEnded = false
    }

    private let shared = OSAllocatedUnfairLock(uncheckedState: Orders())
    // Only the audio thread touches these.
    private var orders = Orders()
    private var needle = Needle()
    private var playing: (samples: UnsafePointer<Int16>, frames: Int, number: Int)?

    func load(_ reel: Reel, at frame: Double) {
        shared.withLockUnchecked {
            ($0.samples, $0.frames, $0.reelNumber) = (reel.samples, reel.frames, $0.reelNumber + 1)
            ($0.move, $0.place, $0.pace, $0.hasEnded) = (frame, frame, 0, false)
        }
    }

    func setDown(_ isDown: Bool) { shared.withLockUnchecked { $0.isDown = isDown; if !isDown { $0.pace = 0 } } }
    func setSpeed(_ speed: Double) { shared.withLockUnchecked { $0.speed = speed } }
    func setHand(_ hand: Double?) { shared.withLockUnchecked { $0.hand = hand } }
    func move(to frame: Double) { shared.withLockUnchecked { ($0.move, $0.place, $0.pace, $0.hasEnded) = (frame, frame, 0, false) } }

    func takeEnd() -> Bool {
        shared.withLockUnchecked { orders in
            defer { orders.hasEnded = false }
            return orders.hasEnded
        }
    }

    /// Sound is asked for in lumps, so between them the place is carried on at the last known pace.
    func place(at time: Double) -> Double {
        shared.withLockUnchecked { min(max($0.place + $0.pace * min(max(time - $0.stamp, 0), 0.1) * sampleRate, 0), Double(max($0.frames, 1))) }
    }

    func fill(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, count: Int) {
        _ = shared.withLockIfAvailableUnchecked { new in
            orders = new
            new.move = nil
        }
        needle.turn(at: orders.speed)
        // A new record goes on only once the needle is up.
        let isChanging = playing?.number != orders.reelNumber
        needle.setDown(orders.isDown && !isChanging)
        if isChanging, needle.isSilent, let samples = orders.samples {
            playing = (samples, orders.frames, orders.reelNumber)
            needle.move(to: orders.move ?? 0)
            needle.setDown(orders.isDown)
        } else if !isChanging, let move = orders.move {
            needle.move(to: move)
            orders.move = nil
        }
        guard let playing else {
            for index in 0..<count { (left[index], right[index]) = (0, 0) }
            return
        }
        let ended = needle.play(playing.samples, frames: playing.frames, left: left, right: right, count: count, volume: 1, hand: orders.hand)
        let place = needle.place, pace = needle.isSilent ? 0 : needle.speed, isSettled = !needle.isJumping && playing.number == orders.reelNumber
        _ = shared.withLockIfAvailableUnchecked { new in
            // Something newer may have been asked for while this was playing.
            guard new.move == nil, isSettled, new.reelNumber == playing.number else { return }
            (new.place, new.pace, new.stamp) = (place, pace, CACurrentMediaTime())
            if ended { (new.hasEnded, new.isDown) = (true, false) }
        }
    }
}
