import SkyEngine
import SwiftUI

/// The loaded screen at one instant: the window with its words and its ruler, and the detail that is pulled up from
/// under it. `seconds` is what an animation moves, and the sky, the numbers and the ruler are all worked out from it, so
/// travelling back to now passes through every hour between.
struct HomePage: View, @preconcurrency Animatable {
    var seconds: Double
    let model: HomeViewModel
    let router: Router
    let forecast: Forecast

    @State private var grip: Date?
    @State private var swipes = SwipeGuard()
    @State private var suns: [SunTimes] = []
    /// Where the words at the top end and those at the bottom begin, in shares of the screen. Larger type moves both.
    @State private var gap = Gap(top: 0.34, bottom: 0.80)
    @State private var motion = PageMotion()
    /// How tall the window is with its words, which is where the detail begins.
    @State private var windowHeight: CGFloat = 0
    /// The page has been pulled up far enough that its foot is over open sky and needs ground of its own.
    @State private var isPulled = false
    /// The words of the window are out of sight, and a short line stands in for them.
    @State private var isAway = false
    /// Detail follows the ruler only once it rests.
    @State private var almanac: Almanac?
    @Environment(\.self) private var environment
    @Environment(\.haptics) private var haptics
    @Environment(SkyConductor.self) private var conductor

    var animatableData: Double {
        get { seconds }
        set { seconds = newValue }
    }

    private enum Anchor { case top, detail }

    private var date: Date { Date(timeIntervalSinceReferenceDate: seconds) }
    private var wording: Wording { model.wording(for: forecast.place) }

    var body: some View {
        if let reading = model.reading(at: date) {
            Window(date: date, place: forecast.place, conditions: reading.conditions,
                   above: [Areas.header, Areas.icons, CGRect(x: 0, y: 0.12, width: 0.5, height: 0.15), CGRect(x: 0, y: 0.27, width: 0.86, height: min(max(gap.top - 0.27, 0.04), 0.7))],
                   below: Areas.ruler(from: min(gap.bottom, 0.86)) + (model.isNow ? [] : [model.now < date ? Areas.nowOnLeft : Areas.nowOnRight]), drop: gap.drop, motion: motion) { inks, pane in
                page(reading, inks, pane)
            }
            // The line that stands over the detail has deep water behind it, up to the top of the screen.
            .transformPreference(StatusInk.self) { if isAway { $0 = true } }
            .onChange(of: Int((seconds / 3600).rounded(.down))) { if grip != nil { haptics?.tick() } }
            .task(id: forecast.updated) {
                suns = (-1...10).compactMap { forecast.place.calendar.date(byAdding: .day, value: $0, to: model.now) }.map { SunTimes(on: $0, place: forecast.place) }
                conductor.prepare(SkyDirector.kinds(in: forecast, from: model.now))
            }
            .task(id: Moment(quarter: Int(model.shown.timeIntervalSince1970 / 900), updated: forecast.updated)) {
                if almanac != nil { try? await Task.sleep(for: .milliseconds(180)) }
                if !Task.isCancelled { almanac = Almanac(forecast, at: model.shown, now: model.now) }
            }
        }
    }

    private struct Moment: Equatable {
        var quarter: Int
        var updated: Date
    }

    private func page(_ reading: Reading, _ inks: Inks, _ pane: Pane) -> some View {
        // Once the page is pulled up its foot leaves the dark end of the sky, so its words turn white on ground of their own.
        let below = isPulled ? Ink(isLight: true, filter: inks.depth) : inks.below
        return ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 0) {
                            header
                            words(reading)
                        }
                        .environment(\.ink, inks.above)
                        .foregroundStyle(inks.above.color)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Anchor.top)).maxY } action: { gap.top = $0 / max(pane.size.height, 1) }
                        CloudSpace(least: gap.top > 0.42 ? pane.size.height * Gap.room : 0, motion: motion)
                        foot(reading, reader)
                            .environment(\.ink, below)
                            .foregroundStyle(below.color)
                            // Gone before it reaches the line at the top. A mask leaves it where VoiceOver can find it.
                            .mask { Rectangle().opacity(isAway ? 0 : 1) }
                            .allowsHitTesting(!isAway)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Anchor.top)).minY } action: { gap.bottom = $0 / max(pane.size.height, 1) }
                    }
                    .padding(.top, pane.insets.top)
                    .padding(.bottom, pane.insets.bottom)
                    .frame(minHeight: pane.size.height)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { windowHeight = $0 }
                    .contentShape(.rect)
                    .onSidewaysDrag(drag, ended: release)
                    .id(Anchor.top)
                    if let almanac {
                        DetailPage(almanac: almanac, remarks: Remarks(units: model.units, wording: wording), now: model.now) { day in pick(day, reader) }
                            .equatable()
                            // Clear of the line that stands over it once it has been pulled up.
                            .padding(.top, pane.insets.top + 60)
                            .padding(.bottom, pane.insets.bottom + 48)
                            .id(Anchor.detail)
                    }
                }
                .background(alignment: .top) {
                    let foot = gap.bottom * pane.size.height
                    Ground(from: min(foot - pane.size.height * 0.10, foot), to: foot, strength: below.filter).padding(.bottom, -900)
                }
                .coordinateSpace(.named(Anchor.top))
                .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView).minY } action: { follow($0, pane) }
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(PageRest(detail: windowHeight))
            .onChange(of: almanac == nil, initial: true) { _, isMissing in
                guard router.opensDetail, !isMissing else { return }
                router.opensDetail = false
                reader.scrollTo(Anchor.detail, anchor: .top)
            }
            .overlay(alignment: .top) { if isAway { line(reading, pane, reader).transition(.opacity) } }
        }
    }

    private func follow(_ offset: CGFloat, _ pane: Pane) {
        motion.offset = offset
        // The line comes in only once the ground has reached the top of the screen, so it never needs a band of its own on the sky.
        let pulled = offset > 24, away = offset > gap.bottom * pane.size.height - pane.insets.top - 20
        if pulled != isPulled { withAnimation(environment.motion(Motion.words)) { isPulled = pulled } }
        if away != isAway { withAnimation(environment.motion(Motion.words)) { isAway = away } }
    }

    // MARK: The window

    private var header: some View {
        HStack(spacing: 0) {
            Text(forecast.place.name).typeStyle(.heading).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 12)
            IconButton(icon: .places, label: "Places") { openPlaces() }
            IconButton(icon: .settings, label: "Settings") { router.sheet = .settings }
        }
        .padding(.leading, Metrics.margin)
        .padding(.trailing, Metrics.margin - 10)
    }

    private func words(_ reading: Reading) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HeroTemperature(degrees: reading.degrees)
            Text(reading.sentence)
                .typeStyle(.sentence)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330, alignment: .leading)
                .id(reading.sentence)
                .transition(.focus)
                .animation(Motion.words, value: reading.sentence)
            if let staleness = model.staleness {
                Button { Task { await model.load() } } label: {
                    Text("Could not update, showing weather \(staleness). \(Text("Try again").underline())").typeStyle(.caption).multilineTextAlignment(.leading)
                        .frame(minHeight: Metrics.target, alignment: .topLeading).contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, 2)
    }

    private func foot(_ reading: Reading, _ reader: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            clock(reading)
            HStack(spacing: 12) {
                // Said plainly on the first screen: none of this weather is real.
                Text("Sample weather").typeStyle(.small)
                Spacer(minLength: 0)
                Button { reveal(reader) } label: {
                    HStack(spacing: 4) {
                        Text("More").typeStyle(.small)
                        IconView(.up, size: 18)
                    }
                    .frame(minWidth: Metrics.target, minHeight: 36, alignment: .trailing)
                    .contentShape(.rect.inset(by: -4))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("More detail")
            }
            .padding(.horizontal, Metrics.margin)
        }
    }

    private func clock(_ reading: Reading) -> some View {
        VStack(spacing: 4) {
            ZStack {
                VStack(spacing: 1) {
                    Text(model.isNow ? "Now" : reading.clock).typeStyle(.heading).monospacedDigit()
                    Text(reading.day).typeStyle(.caption)
                }
                HStack {
                    if model.now < date { returnButton(.back) }
                    Spacer()
                    if model.now > date { returnButton(.forward) }
                }
                .opacity(model.isNow ? 0 : 1)
                .animation(Motion.words, value: model.isNow)
            }
            TimeRuler(time: date, now: model.now, forecast: forecast, suns: suns, wording: wording)
                .contentShape(.rect)
                .onTapGesture { if swipes.allowsTap() { goBack() } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time")
        .accessibilityValue(model.isNow ? "Now, \(reading.day)" : "\(reading.day), \(reading.clock), \(reading.degrees) degrees")
        .accessibilityHint("Swipe up or down to move by an hour")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.step(1)
            case .decrement: model.step(-1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Back to now", goBack)
        .accessibilityAction(named: "Next day") { model.step(24) }
        .accessibilityAction(named: "Previous day") { model.step(-24) }
    }

    /// Points towards now, on the side of the ruler where now lies.
    private func returnButton(_ icon: Icon) -> some View {
        Button { if swipes.allowsTap() { goBack() } } label: {
            HStack(spacing: 3) {
                if icon == .back { IconView(icon, size: 18) }
                Text("Now").typeStyle(.caption)
                if icon == .forward { IconView(icon, size: 18) }
            }
            .frame(minWidth: Metrics.target, minHeight: Metrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, Metrics.margin - 6)
    }

    // MARK: The detail

    /// Which weather the detail is about, once the words that said so have gone. It leads back to the top.
    private func line(_ reading: Reading, _ pane: Pane, _ reader: ScrollViewProxy) -> some View {
        Button { withAnimation(environment.motion(Motion.settle)) { reader.scrollTo(Anchor.top, anchor: .top) } } label: {
            HStack(spacing: 10) {
                Text(forecast.place.name).typeStyle(.heading).lineLimit(1)
                Text(Remarks.degrees(reading.degrees)).typeStyle(.heading).monospacedDigit()
                Spacer(minLength: 0)
                Text(model.isNow ? "Now" : "\(reading.day), \(reading.clock)").typeStyle(.caption).monospacedDigit().lineLimit(1)
            }
            .minimumScaleFactor(0.6)
            .padding(.horizontal, Metrics.margin)
            .frame(minHeight: Metrics.target + 4)
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Ink.light)
        .padding(.top, pane.insets.top)
        .padding(.bottom, 26)
        .background {
            // What scrolls up fades out under the line.
            LinearGradient(stops: [.init(color: Ink.deep, location: 0), .init(color: Ink.deep, location: 0.64), .init(color: Ink.deep.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
        }
        .accessibilityHint("Goes back to the top")
    }

    private func openPlaces() {
        withAnimation(environment.motion(Motion.settle)) { router.showsPlaces = true }
    }

    private func reveal(_ reader: ScrollViewProxy) {
        haptics?.settle()
        withAnimation(environment.motion(Motion.settle)) { reader.scrollTo(Anchor.detail, anchor: .top) }
    }

    private func pick(_ day: Date, _ reader: ScrollViewProxy) {
        haptics?.settle()
        withAnimation(environment.motion(Motion.travel)) { model.visit(day) }
        withAnimation(environment.motion(Motion.settle)) { reader.scrollTo(Anchor.top, anchor: .top) }
    }

    // MARK: Moving through time

    private func drag(_ drag: SidewaysDrag) {
        swipes.moved()
        let start = grip ?? date
        if grip == nil {
            grip = start
            haptics?.ready()
        }
        model.travel(to: start.addingTimeInterval(-Double(drag.distance / Metrics.hour) * 3600))
    }

    private func release(_ drag: SidewaysDrag) {
        swipes.ended()
        guard let start = grip else { return }
        grip = nil
        // Runs on as far as the finger was going, and stays where it stops.
        withAnimation(environment.motion(Motion.coast)) { model.travel(to: start.addingTimeInterval(-Double(drag.predictedDistance / Metrics.hour) * 3600)) }
    }

    private func goBack() {
        guard !model.isNow else { return }
        haptics?.settle()
        withAnimation(environment.motion(Motion.travel)) { model.returnToNow() }
    }
}
