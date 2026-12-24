import SwiftUI

/// The populated home: one disc at a time, held to light it, paged sideways, and pulled
/// up into a list.
///
/// Holding, paging, pulling and turning a dial all begin with the same touch, so one
/// gesture follows the finger and decides which it is. Separate gestures would compete.
struct HomeStage: View {
    var content: HomeContent
    var model: HomeViewModel
    @Binding var isList: Bool

    @Environment(Router.self) private var router
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Set the first time a light is held on. Until then the disc says what to do.
    @AppStorage("hasHeldALight") private var hasHeld = false

    @GestureState private var finger: DragGesture.Value?
    @State private var grip: Grip?
    @State private var focused: Habit.ID?
    @State private var position: CGFloat = 0
    @State private var spread: CGFloat = 0
    @State private var touch = DiscTouch()
    @State private var dial: DialTurn?
    @State private var moons: [Habit.ID: CGPoint] = [:]
    @State private var hold: Task<Void, Never>?
    @State private var resting: Task<Void, Never>?
    @State private var isSaving = false
    @State private var hint: String?
    /// The habit last asked for by name, which the list scrolls to.
    @State private var wanted: Habit.ID?
    @State private var size = CGSize(width: 393, height: 640)

    private enum Grip: Equatable {
        case undecided, holding(since: Date), paging(from: Int), pulling, dialling, name
        /// The finger is still down but has nothing left to do.
        case spent
    }

    private var layout: HomeLayout { HomeLayout(size: size) }
    private var page: Int { content.habits.firstIndex { $0.id == focused } ?? 0 }
    private var current: HomeHabit? { content.habits.indices.contains(page) ? content.habits[page] : nil }
    /// Large text needs the room the discs would take, and a day with nothing due has no discs.
    private var isListOnly: Bool { typeSize.isAccessibilitySize || content.habits.isEmpty }

    var body: some View {
        // The stage draws at the size it was last given. As an overlay it cannot push that
        // size back up when the screen is shorter than the first guess.
        Color.clear.overlay(alignment: .topLeading) { layers }
            .coordinateSpace(.named(HomeList.space))
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .onAppear { settleIn(isArriving: false) }
            .onChange(of: (content.habits + content.resting).map(\.id)) { settleIn(isArriving: true) }
            // A new habit is asked for once its sheet has gone, by when the stage has been here all along.
            .onChange(of: router.homeFocus) { bringIntoView(isArriving: true) }
            .onChange(of: isList) { _, isOn in
                withAnimation(environment.motion(Motion.travel)) { spread = isOn ? 1 : 0 }
            }
    }

    private var layers: some View {
        ZStack(alignment: .topLeading) {
            if !isListOnly { stage }
            HomeList(content: content, spread: isListOnly ? 1 : spread, touch: touch, wanted: wanted,
                     onMoonMoved: { moons[$0] = $1 }, onOpen: open, onPress: pressMoon, onHeld: { habit in toggle(habit) },
                     onPulledDown: { if !isListOnly { setList(false) } })
                .opacity(isListOnly ? 1 : Double(max(0, spread * 2.4 - 1.4)))
                .offset(y: isListOnly ? 0 : (1 - min(spread, 1)) * 50)
                .allowsHitTesting(isListOnly || isList)
                .hiddenFromVoiceOver(!isListOnly && !isList)
        }
    }

    // MARK: The stage

    private var stage: some View {
        ZStack(alignment: .topLeading) {
            HomeField(habits: content.habits, layout: layout, position: position, spread: spread, touch: touch, dial: dial,
                      moons: moons, isEverythingLit: content.isEverythingLit)
            if let current, !hasHeld, current.progress == 0, touch.level == nil, dial == nil { invitation }
            HomeCaptions(habits: content.habits, today: content.day, layout: layout, position: position, hint: hint,
                         liveAmount: dial?.amount, isNamePressed: grip == .name)
                .offset(y: layout.captionTop - spread * 60)
                .opacity(Double(max(0, 1 - spread * 2.4)))
                .blur(radius: spread * 10)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(HomeList.space))
            .updating($finger) { value, finger, _ in finger = value })
        // Gesture state also clears when the system takes the touch away, which an
        // `onEnded` would never hear about. A disc must not be left half lit.
        .onChange(of: finger) { old, new in
            switch (old, new) {
            case (nil, let new?): began(new)
            case (_, let new?): moved(new)
            case (let old?, nil): ended(old)
            case (nil, nil): break
            }
        }
        .allowsHitTesting(!isList)
        .modifier(StageAccessibility(habit: current, page: page, count: content.habits.count, onToggle: toggle,
                                     onOpen: open, onStep: { move(to: page + $0) }, onAdjust: adjust))
        // After the stage has become one element. Hidden any earlier, that element is
        // made afterwards and stays behind on top of the list.
        .accessibilityHidden(isList)
    }

    private var invitation: some View {
        Text("Hold")
            .textStyle(.body)
            .foregroundStyle(palette.textQuiet.color)
            .position(layout.center)
            .opacity(Double(max(0, 1 - spread * 14)) * Double(max(0, 1 - abs(position - CGFloat(page)) * 4)))
            .transition(.opacity)
            .allowsHitTesting(false)
    }

    // MARK: Following the finger

    private func began(_ value: DragGesture.Value) {
        guard !isSaving, let current else { return }
        let point = value.startLocation
        if let goal = current.goal, layout.isOnDial(point) {
            grip = .dialling
            haptics?.tick()
            touch = DiscTouch(id: current.id)
            dial = DialTurn(goal: goal.amount, amount: current.isLit ? goal.amount : current.amount, turn: layout.turn(at: point))
        } else if layout.isOnDisc(point) {
            grip = .holding(since: .now)
            beginHold(current, at: layout.focus(at: point))
        } else {
            let nameBottom = layout.captionTop + 84
            grip = (layout.captionTop - 8...nameBottom).contains(point.y) ? .name : .undecided
        }
    }

    private func moved(_ value: DragGesture.Value) {
        let (dx, dy) = (value.translation.width, value.translation.height)
        switch grip {
        case .undecided, .name:
            if hypot(dx, dy) > 8 { setOff(dx, dy) }
        case .holding(let start):
            // Moving straight away is a swipe. Once the light has begun to grow, the finger
            // has it, and carries it about until it leaves the disc.
            if start.timeIntervalSinceNow > -0.2, hypot(dx, dy) > 14 {
                letGo()
                setOff(dx, dy)
            } else if layout.isNearDisc(value.location) {
                withAnimation(environment.motion(Motion.follow)) { touch.focus = layout.focus(at: value.location) }
            } else {
                letGo()
                grip = .spent
            }
        case .paging(let start):
            let last = CGFloat(content.habits.count - 1)
            let raw = CGFloat(start) - dx / layout.spacing
            // Past either end it gives a little and pulls back.
            position = raw < 0 ? raw * 0.25 : raw > last ? last + (raw - last) * 0.25 : raw
        case .pulling:
            spread = min(max(-dy / (layout.size.height * 0.6), 0), 0.9)
        case .dialling:
            guard var turning = dial else { return }
            let before = turning.amount
            turning.move(to: layout.turn(at: value.location))
            dial = turning
            if turning.amount != before { haptics?.tick() }
        case .spent, nil:
            break
        }
    }

    /// The finger has set off across the stage rather than resting on anything.
    private func setOff(_ dx: CGFloat, _ dy: CGFloat) {
        rest(after: 0)
        grip = abs(dx) > abs(dy) ? .paging(from: page) : .pulling
    }

    private func ended(_ value: DragGesture.Value) {
        let last = grip
        grip = nil
        switch last {
        case .holding:
            letGo()
            if !isSaving { suggestHolding() }
        case .name:
            if let current { open(current) }
        case .paging(let start):
            move(to: layout.page(from: start, dragged: value.translation.width,
                                 predicted: value.predictedEndTranslation.width, count: content.habits.count))
        case .pulling:
            let isUp = -value.predictedEndTranslation.height > layout.size.height * 0.28
            if isUp { setList(true) } else { withAnimation(environment.motion(Motion.travel)) { spread = 0 } }
        case .dialling:
            finishDial()
        case .undecided, .spent, nil:
            break
        }
    }

    private func move(to page: Int) {
        guard content.habits.indices.contains(page) else { return }
        if content.habits[page].id != focused { haptics?.tick() }
        focused = content.habits[page].id
        withAnimation(environment.motion(Motion.settle)) { position = CGFloat(page) }
    }

    private func setList(_ isOn: Bool) {
        haptics?.tick()
        // Already on its way when pulled, so the change alone would not animate it home.
        withAnimation(environment.motion(Motion.travel)) { spread = isOn ? 1 : 0 }
        isList = isOn
    }

    private func settleIn(isArriving: Bool) {
        if !content.habits.contains(where: { $0.id == focused }) { focused = content.firstUnlit }
        position = CGFloat(page)
        if isList { spread = 1 }
        bringIntoView(isArriving: isArriving)
    }

    /// Pages to the habit the router asks for. One that is not due today has no disc, so the
    /// list is opened to show it there. Does nothing until the habit has loaded.
    private func bringIntoView(isArriving: Bool) {
        guard let id = router.homeFocus else { return }
        if content.habits.contains(where: { $0.id == id }) {
            focused = id
            withAnimation(isArriving ? environment.motion(Motion.travel) : nil) { position = CGFloat(page) }
        } else if content.resting.contains(where: { $0.id == id }) {
            if !isListOnly, !isList { setList(true) }
        } else {
            return
        }
        wanted = id
        router.homeFocus = nil
    }

    private func open(_ habit: HomeHabit) {
        router.openHabit(habit.id)
    }

    // MARK: Lighting

    private func beginHold(_ habit: HomeHabit, at focus: UnitPoint) {
        haptics?.kindle()
        // Placed without animation: the light starts under the finger, it does not slide there.
        touch = DiscTouch(id: habit.id, level: habit.progress, focus: focus)
        withAnimation(environment.motion(Motion.kindle)) { touch.level = habit.isLit ? 0 : 1 }
        hold = Task {
            try? await Task.sleep(for: .seconds(Motion.kindleDuration))
            guard !Task.isCancelled else { return }
            grip = nil
            await commit(habit)
        }
    }

    /// The finger lifted or wandered before the light caught.
    private func letGo() {
        guard !isSaving else { return }
        hold?.cancel()
        withAnimation(environment.motion(Motion.fade)) { touch.level = nil }
        rest(after: 0.6)
    }

    /// Hands the disc back to its picture once nothing about it is changing, which is
    /// what keeps paging cheap.
    private func rest(after seconds: Double) {
        resting?.cancel()
        resting = Task {
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard !Task.isCancelled, touch.level == nil, dial == nil, !isSaving else { return }
            touch = DiscTouch()
        }
    }

    private func toggle(_ habit: HomeHabit) {
        guard !isSaving else { return }
        withAnimation(environment.motion(Motion.fade)) {
            touch = DiscTouch(id: habit.id, level: habit.isLit ? 0 : 1)
        }
        Task { await commit(habit) }
    }

    private func pressMoon(_ habit: HomeHabit, _ isDown: Bool) {
        guard !isSaving else { return }
        if isDown {
            haptics?.kindle()
            touch = DiscTouch(id: habit.id)
            withAnimation(environment.motion(Motion.kindle)) { touch.level = habit.isLit ? 0 : 1 }
        } else {
            withAnimation(environment.motion(Motion.fade)) { touch.level = nil }
            rest(after: 0.6)
        }
    }

    /// Saves, holding the light steady until the saved value can take its place.
    private func commit(_ habit: HomeHabit) async {
        isSaving = true
        defer { isSaving = false }
        let isLast = !habit.isLit && content.litCount == content.habits.count - 1
        if habit.isLit {
            haptics?.putOut()
            await model.putOut(habit.id)
        } else {
            catchLight()
            if await model.light(habit.id) {
                hasHeld = true
                if isLast { haptics?.everythingLit() }
            }
        }
        withAnimation(environment.motion(Motion.afterglow)) {
            touch = DiscTouch(id: habit.id, focus: touch.focus)
        }
        rest(after: 1.1)
    }

    /// A soft pop of brightness.
    private func catchLight() {
        haptics?.caught()
        withAnimation(environment.motion(Motion.catching)) { touch.flare = 1 }
    }

    private func suggestHolding() {
        guard let current, !current.isLit else { return }
        withAnimation(environment.motion(Motion.settle)) { hint = "Hold to mark it done" }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(environment.motion(Motion.settle)) { hint = nil }
        }
    }

    // MARK: Counting

    private func finishDial() {
        guard let current, let turning = dial else { return }
        save(turning.amount, for: current)
    }

    private func adjust(_ step: Int) {
        guard let current, let goal = current.goal else { return }
        save(min(max((current.isLit ? goal.amount : current.amount) + step, 0), goal.amount), for: current)
    }

    private func save(_ amount: Int, for habit: HomeHabit) {
        isSaving = true
        let isFinished = !habit.isLit && amount == habit.goal?.amount
        let isLast = isFinished && content.litCount == content.habits.count - 1
        if isFinished { catchLight() }
        Task {
            let isSaved = await model.setAmount(amount, for: habit.id)
            isSaving = false
            withAnimation(environment.motion(isFinished ? Motion.afterglow : Motion.settle)) {
                dial = nil
                touch = DiscTouch(id: habit.id)
            }
            rest(after: 1.1)
            if isLast, isSaved { haptics?.everythingLit() }
        }
    }
}
