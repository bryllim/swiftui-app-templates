import SwiftUI

/// A card in use: the deck's stone above, the word alone in the middle, and below it whatever answers it.
struct StudyStage: View {
    let model: StudyViewModel
    let session: StudySession
    /// Something already written, for pictures.
    var typed = ""

    @State private var turn: CGFloat = 0
    @State private var pull = CGSize.zero
    @State private var aim: Grade?
    /// 0 while the word is being looked at, 1 when it has gone.
    @State private var leaving: CGFloat = 0
    @State private var leftWith: Grade?
    @State private var nudge = StoneView.Nudge()
    @State private var said: String?
    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.self) private var environment

    private var card: StudyCard { session.card }
    private var isTurned: Bool { model.phase == .answer }
    /// At the largest sizes the answers would cover half the screen, so they come after the word and scroll with it.
    private var isInline: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                // With the keyboard up there is hardly room for the word.
                header(diameter: proxy.size.height < 500 ? 40 : 74)
                GeometryReader { room in
                    ScrollView {
                        VStack(spacing: 0) {
                            word(in: room.size)
                                .frame(maxWidth: .infinity, minHeight: isInline ? nil : room.size.height)
                                .padding(.vertical, isInline ? Metrics.large : 0)
                            if isInline {
                                Spacer(minLength: Metrics.large)
                                footer
                            }
                        }
                        .frame(minHeight: room.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .contentShape(.rect)
                    .onTapGesture { flip() }
                    .simultaneousGesture(drag, including: card.mode == .type && !isTurned ? .none : .all)
                    .mask { fade }
                }
                if !isInline { footer }
            }
            .overlay { EdgeLight(aim: aim, strength: strength).ignoresSafeArea() }
        }
        .onChange(of: model.phase, initial: true) { _, phase in
            withAnimation(environment.motion(.easeInOut(duration: 0.62))) { turn = phase == .answer ? 1 : 0 }
        }
        .task(id: card.showing) {
            // A word to be listened to is said as it arrives.
            if card.mode == .listen, !isTurned { await model.speak() }
        }
        .accessibilityElement(children: .contain)
    }

    /// The word passes out of sight above the answers and under the stone, and is never cut by either.
    private var fade: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: isInline ? 34 : 22)
        }
        .padding(.horizontal, -60)
    }

    private func header(diameter: CGFloat) -> some View {
        VStack(spacing: 10) {
            StoneView(look: StoneLook(choice: model.stone, share: session.share, mood: .studying), diameter: diameter, entrance: [0, 0.9, 0], nudge: nudge)
            Text(said ?? "\(session.left) left").textStyle(.caption).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(palette.textQuiet.color)
                .id(said ?? "left")
                .transition(.focus)
                .contentTransition(.numericText(countsDown: true))
        }
        .padding(.top, Metrics.small)
        .animation(environment.motion(Motion.focus), value: said)
        .animation(environment.motion(Motion.focus), value: session.left)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func word(in room: CGSize) -> some View {
        if card.mode == .listen, !isTurned, leaving == 0 {
            SpokenWord(isSpeaking: model.isSpeaking) { Task { await model.speak() } }
                .id(card.showing)
                .transition(.focus)
        } else {
            TurningWord(card: card, turn: turn, width: room.width - Metrics.margin * 2)
                .id(card.showing)
                .transition(.asymmetric(insertion: .focus, removal: .identity))
                .offset(x: pull.width * 0.5, y: pull.height * 0.5)
                .modifier(Departing(amount: leaving, isLit: leftWith?.isRemembered ?? true, distance: room.height * 0.5))
        }
    }

    private var footer: some View {
        ZStack(alignment: .bottom) {
            if isTurned {
                VStack(spacing: Metrics.medium) {
                    if let verdict = model.verdict { VerdictLine(verdict: verdict) }
                    GradeCrown(waits: card.waits, suggestion: model.verdict?.suggestion, aim: aim, strength: strength) { answer($0) }
                }
                .transition(.focus)
            } else {
                question.transition(.focus)
            }
        }
        .animation(environment.motion(Motion.focus), value: isTurned)
        .padding(.horizontal, isTurned && !isInline ? Metrics.medium : Metrics.margin)
        .padding(.bottom, Metrics.medium)
        .frame(minHeight: 94, alignment: .bottom)
    }

    @ViewBuilder
    private var question: some View {
        switch card.mode {
        case .recall, .listen: Button("Show the answer") { flip() }.buttonStyle(PrimaryButtonStyle())
        case .choose:
            OptionList(options: card.options) { option in
                haptics?.turned()
                model.choose(option)
            }
        case .type:
            AnswerField(check: { text in
                haptics?.turned()
                model.type(text)
            }, startsWith: typed)
            .id(card.showing)
        }
    }

    // MARK: Turning and answering

    /// Where something is to be chosen or written, touching the word does not give it away.
    private var isFlippable: Bool { !isTurned && leaving == 0 && (card.mode == .recall || card.mode == .listen) }

    private func flip() {
        guard isFlippable else { return }
        haptics?.turned()
        model.turn()
    }

    private func answer(_ grade: Grade) {
        guard isTurned, leaving == 0 else { return }
        leftWith = grade
        let count = nudge.count + 1
        said = grade.isRemembered ? "Again in \(card.waits[grade] ?? "")" : "Not yet"
        nudge = StoneView.Nudge(count: count, isLit: grade.isRemembered)
        if grade.isRemembered { haptics?.lit() } else { haptics?.dulled() }
        withAnimation(environment.motion(.easeIn(duration: 0.24))) { leaving = 1 }
        Task {
            try? await Task.sleep(for: .milliseconds(230))
            var plain = Transaction()
            plain.disablesAnimations = true
            // The next word must start as a question, not animate back into one.
            withTransaction(plain) { (turn, leaving, pull, aim) = (0, 0, .zero, nil) }
            await model.answer(grade)
            if let problem = model.problem {
                haptics?.refused()
                said = problem.title
            }
            if model.phase == .answer { turn = 1 }
            try? await Task.sleep(for: .seconds(model.problem == nil ? 1 : 4))
            // Unless another answer has been given meanwhile and has something to say itself.
            if nudge.count == count { said = nil }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let move = value.translation
                guard isTurned else {
                    // The light follows the finger, whichever way it goes.
                    if isFlippable, card.mode == .recall { turn = min(max(max(abs(move.width), abs(move.height)) / 260, 0), 0.94) }
                    return
                }
                // At the largest sizes a drag up or down is for reading the rest of the answer.
                guard leaving == 0, !isInline || abs(move.width) > abs(move.height) else { return }
                let throwing = CardThrow(move, isSideways: isInline)
                pull = throwing.pull
                if let next = throwing.aim, next != aim {
                    aim = next
                    haptics?.tick()
                }
            }
            .onEnded { value in
                let reach = hypot(value.predictedEndTranslation.width, value.predictedEndTranslation.height)
                if !isTurned {
                    if turn > 0.34 || (reach > 200 && isFlippable) { flip() } else { withAnimation(environment.motion(Motion.settle)) { turn = 0 } }
                } else if let grade = CardThrow(value.translation, isSideways: isInline).grade(reach: reach) {
                    answer(grade)
                } else {
                    withAnimation(environment.motion(Motion.settle)) { (pull, aim) = (.zero, nil) }
                }
            }
    }

    private var strength: CGFloat { aim == nil ? 0 : CardThrow(pull, isSideways: isInline).strength }
}

/// What dragging a turned card says: left for again, right for good, up for easy, down for hard.
struct CardThrow: Hashable, Sendable {
    /// How far the card itself moves.
    let pull: CGSize

    /// - Parameter isSideways: at the largest sizes only left and right count, because up and down scroll the answer.
    init(_ move: CGSize, isSideways: Bool) {
        pull = !isSideways ? move : abs(move.width) > abs(move.height) ? CGSize(width: move.width, height: 0) : .zero
    }

    private var length: CGFloat { hypot(pull.width, pull.height) }

    /// The grade it points at, once it has gone far enough to point at all.
    var aim: Grade? {
        guard length > 40 else { return nil }
        return abs(pull.width) > abs(pull.height) ? (pull.width < 0 ? .again : .good) : (pull.height < 0 ? .easy : .hard)
    }

    /// 1 when letting go would answer.
    var strength: CGFloat { min(length / 130, 1) }

    /// The answer it gives if let go now, with a flick that would carry it `reach` points.
    func grade(reach: CGFloat) -> Grade? { strength > 0.95 || reach > 280 ? aim : nil }
}
