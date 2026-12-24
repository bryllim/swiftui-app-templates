import SwiftUI

/// One lift, one set, one button. Two wheels under a ring of steel that heats with the effort they ask for.
struct LiveSessionScreen: View {
    let viewModel: LiveSessionViewModel
    var leave: () -> Void = {}
    var open: (SheetRoute) -> Void = { _ in }
    var finish: () async -> Void = {}
    @ScaledMetric(relativeTo: .subheadline) private var footnotes: CGFloat = 38
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                LiveSkeleton()
            case .empty:
                EmptyPanel(title: "No session running", message: "Start one from Today and it opens here.", state: .cold,
                           actionTitle: "Back to today", action: leave)
            case .failed(let failure):
                FailurePanel(failure: failure) { await viewModel.load() }
                    .overlay(alignment: .topLeading) { IconButton(icon: .chevronDown, label: "Back to today", action: leave).padding(.leading, 14) }
            case .loaded(let active):
                loaded(active)
            }
        }
        .foregroundStyle(palette.ink.color)
        .background { Ground() }
        // Everything here is already several times the largest text size; more would push the wheels off the page.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .task { await viewModel.load() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { viewModel.resume() } }
        .sensoryFeedback(.success, trigger: viewModel.restsFinished)
        .onChange(of: viewModel.restsFinished) {
            AccessibilityNotification.Announcement("Rest is over. \(viewModel.nextSetText)").post()
        }
    }

    private func loaded(_ active: ActiveSession) -> some View {
        GeometryReader { proxy in
            let metrics = LiveMetrics(size: proxy.size, footnotes: footnotes)
            ZStack(alignment: .top) {
                if viewModel.phase != .complete {
                    LiveRing(effort: viewModel.effort, rest: active.rest, position: weightPosition(active), strikes: viewModel.logCount,
                             size: proxy.size, top: metrics.ringTop)
                        .transition(.opacity)
                }
                switch viewModel.phase {
                case .lifting:
                    LiftFace(viewModel: viewModel, active: active, metrics: metrics).transition(motion.handover)
                case .resting(let rest):
                    RestFace(viewModel: viewModel, rest: rest, metrics: metrics).transition(motion.handover)
                case .complete:
                    CompleteFace(viewModel: viewModel).padding(.top, 44).padding(.bottom, 72).transition(motion.handover)
                }
                bar(active)
                VStack {
                    Spacer()
                    mainButton.padding(.horizontal, 20).padding(.bottom, proxy.safeAreaInsets.bottom > 0 ? 4 : 16)
                }
            }
            .animation(motion.move, value: viewModel.phase)
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: viewModel.logCount)
    }

    private func weightPosition(_ active: ActiveSession) -> Int {
        guard let exercise = active.current?.exercise else { return 0 }
        return active.weight.hundredths / max(exercise.equipment.step(in: active.weight.unit).hundredths, 1)
    }

    private func bar(_ active: ActiveSession) -> some View {
        HStack(spacing: 0) {
            IconButton(icon: .chevronDown, label: "Leave, keep the session", action: leave)
            Spacer()
            TimelineView(.periodic(from: active.session.startedAt, by: 60)) { timeline in
                let elapsed = DurationFormat.words(timeline.date.timeIntervalSince(active.session.startedAt))
                Text(elapsed).type(.label).foregroundStyle(palette.inkSoft.color)
                    .accessibilityLabel("Session time, \(elapsed)")
            }
            Spacer()
            IconButton(icon: .order, label: "All lifts, and finish") { open(.runningOrder) }
        }
        .padding(.horizontal, 14)
    }

    @ViewBuilder private var mainButton: some View {
        switch viewModel.phase {
        case .lifting:
            PrimaryButton(title: "Log set \(viewModel.setNumber)") { withAnimation(motion.move) { viewModel.logSet() } }
                .accessibilityHint("Then rest starts")
        case .resting:
            PrimaryButton(title: "Skip rest") { withAnimation(motion.move) { viewModel.endRest() } }
        case .complete:
            SlideToFinish(action: finish)
        }
    }
}

/// Where things sit, worked out once from the space there is. Short phones get smaller wheels, not fewer things.
struct LiveMetrics {
    let ringTop: CGFloat = 56
    let titleTop: CGFloat
    let titleHeight: CGFloat = 62
    let wheels: CGFloat
    let digit: CGFloat
    let restCenter: CGFloat
    /// The button and the air around it.
    private static let button: CGFloat = 88

    /// `footnotes` is the height of two lines of small text at the reader's size.
    init(size: CGSize, footnotes: CGFloat) {
        // The channel and dial edge of the ring at the middle of the screen.
        let thickness = LiveRing.large(in: size.width) / 2 * (1 - RingShape.dial)
        titleTop = ringTop + thickness + 12
        wheels = max(size.height - titleTop - titleHeight - Self.button - min(footnotes, 64), 200)
        // Three figures and a small decimal must fit across, and two wheels down.
        digit = min((size.width - 44) / 2.86, wheels / 2 / 1.6)
        restCenter = ringTop + LiveRing.small(in: size) / 2
    }
}

private struct LiftFace: View {
    let viewModel: LiveSessionViewModel
    let active: ActiveSession
    let metrics: LiveMetrics
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        VStack(spacing: 0) {
            title.frame(height: metrics.titleHeight, alignment: .top).padding(.top, metrics.titleTop)
            VStack(spacing: 0) {
                let unit = viewModel.preferences.unit
                NumberWheel(label: "Weight", spokenValue: "\(WeightFormat.number(active.weight, in: unit)) \(unit.name.lowercased())",
                            unit: unit.symbol, size: metrics.digit, pitch: metrics.digit * 0.86, glow: viewModel.effort,
                            figure: { viewModel.weight(at: $0).map { WheelFigure(WeightFormat.number($0, in: unit)) } },
                            nudge: { viewModel.nudgeWeight(by: $0) })
                NumberWheel(label: "Reps", spokenValue: "\(active.reps)", unit: active.reps == 1 ? "rep" : "reps",
                            size: metrics.digit, pitch: metrics.digit * 0.86,
                            figure: { viewModel.reps(at: $0).map { WheelFigure("\($0)") } },
                            nudge: { viewModel.nudgeReps(by: $0) })
            }
            .frame(height: metrics.wheels)
            footnotes
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var title: some View {
        VStack(spacing: 4) {
            Text(active.current?.exercise.name ?? "").type(.title).lineLimit(1).minimumScaleFactor(0.55)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 10) {
                SetMarks(done: active.current?.sets.count ?? 0, target: active.current?.targetSets ?? 0)
                Text("Set \(viewModel.setNumber) of \(max(active.current?.targetSets ?? 0, viewModel.setNumber))")
                    .type(.label).foregroundStyle(palette.inkSoft.color)
            }
        }
        .padding(.horizontal, 44)
    }

    /// Last time on the left, what to put on the bar on the right.
    private var footnotes: some View {
        VStack(spacing: 2) {
            if let notice = viewModel.notice {
                NoticeLine(text: notice)
            } else {
                // Side by side while both fit at full size, and one above the other when they do not.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text(rival)
                        Spacer(minLength: 24)
                        if let plates = viewModel.plates { Text(plates.instruction) }
                    }
                    VStack(spacing: 2) {
                        Text(rival)
                        if let plates = viewModel.plates { Text(plates.instruction) }
                    }
                    .frame(maxWidth: .infinity)
                }
                .type(.label)
                .foregroundStyle(palette.inkSoft.color)
                .lineLimit(1)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
    }

    private var rival: String {
        guard let rival = viewModel.rival else { return "First time" }
        let load = rival.weight.isZero ? "\(rival.reps) reps"
            : "\(WeightFormat.number(rival.weight, in: viewModel.preferences.unit)) × \(rival.reps)"
        return switch viewModel.standing {
        case .ahead: "Above last time, \(load)"
        case .level: "Same as last time"
        default: "Last time \(load)"
        }
    }
}

private struct RestFace: View {
    let viewModel: LiveSessionViewModel
    let rest: RestTimer
    let metrics: LiveMetrics
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion

    var body: some View {
        GeometryReader { proxy in
            let ring = LiveRing.small(in: proxy.size)
            TimelineView(.periodic(from: rest.startedAt, by: 0.25)) { timeline in
                let seconds = rest.secondsShown(at: timeline.date)
                VStack(spacing: 4) {
                    let parts = DurationFormat.clock(seconds).split(separator: ":")
                    // Only the seconds need columns; a 1 before the colon would leave a hole in them.
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(parts.first ?? "0"):").font(TypeStyle.font(size: ring * 0.215, isTabular: false))
                        Text(parts.last ?? "00").font(TypeStyle.font(size: ring * 0.215))
                    }
                        .tracking(-ring * 0.008)
                        .contentTransition(motion.isReduced ? .opacity : .numericText(countsDown: true))
                        .animation(motion.swap, value: seconds)
                    Text(viewModel.recordText ?? "Rest").type(.label).foregroundStyle(palette.inkSoft.color)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rest, \(DurationFormat.spoken(seconds)) left")
            }
            .frame(width: ring * 0.7)
            .position(x: proxy.size.width / 2, y: metrics.restCenter)

            VStack(spacing: 4) {
                HStack(spacing: 44) {
                    TextButton(title: "15 s less") { viewModel.adjustRest(by: -15) }
                    TextButton(title: "15 s more") { viewModel.adjustRest(by: 15) }
                }
                Spacer(minLength: 0)
                Text(viewModel.current?.exercise.name ?? "").type(.title).lineLimit(1).minimumScaleFactor(0.6)
                Text(viewModel.nextSetText).type(.label).foregroundStyle(palette.inkSoft.color)
                Spacer(minLength: 0)
                TextButton(title: "Undo set", icon: .undo, isQuiet: true) { withAnimation(motion.move) { viewModel.undoLastSet() } }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, metrics.restCenter + ring / 2 + 18)
            .padding(.bottom, 74)
        }
    }
}

private struct CompleteFace: View {
    let viewModel: LiveSessionViewModel

    var body: some View {
        VStack(spacing: 0) {
            EmptyPanel(title: "Every set is done", message: "Slide the weight across to put the session in your log.", state: .hot)
            if let notice = viewModel.notice { NoticeLine(text: notice).padding(.horizontal, 24) }
            HStack(spacing: 30) {
                TextButton(title: "One more set", icon: .plus) { viewModel.addSet() }
                TextButton(title: "Undo", icon: .undo) { viewModel.undoLastSet() }
            }
            .padding(.bottom, 16)
        }
    }
}

private struct LiveSkeleton: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = LiveMetrics(size: proxy.size, footnotes: 38), large = LiveRing.large(in: proxy.size.width)
            ZStack(alignment: .top) {
                IdleRing(hasDial: false).frame(width: large, height: large).mask { LiveRing.falloff(isWhole: false, side: large) }
                    .position(x: proxy.size.width / 2, y: metrics.ringTop + large / 2)
                VStack(spacing: metrics.digit * 0.7) {
                    Bone(width: 170, height: 24)
                    Bone(width: metrics.digit * 2.2, height: metrics.digit * 0.7)
                    Bone(width: metrics.digit * 0.8, height: metrics.digit * 0.7)
                }
                .padding(.top, metrics.titleTop)
            }
        }
        .loading()
    }
}

#Preview("Lifting") { LiveSessionScreen(viewModel: LiveSessionViewModel(context: .demo(active: .demo()))) }
#Preview("Resting") { LiveSessionScreen(viewModel: LiveSessionViewModel(context: .demo(active: .demo(rest: 107)))) }
#Preview("Loading") { LiveSessionScreen(viewModel: LiveSessionViewModel(context: .demo(.loading))) }
#Preview("Empty") { LiveSessionScreen(viewModel: LiveSessionViewModel(context: .demo(.empty))) }
#Preview("Error") { LiveSessionScreen(viewModel: LiveSessionViewModel(context: .demo(.error))) }
