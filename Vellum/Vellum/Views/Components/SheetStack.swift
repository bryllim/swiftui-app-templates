import SwiftUI

/// Where a sheet goes as it scrolls.
///
/// In the middle of the screen sheets lie a band apart. At the top they stop and sink back as the next one
/// slides over. Towards the bottom the gaps close, so the days to come fan out like the edge of a pile and
/// dissolve into the light.
struct SheetPath: Sendable {
    /// Where sheets stop at the top.
    var top: CGFloat
    /// Height of the screen.
    var height: CGFloat
    /// How much of an ordinary sheet shows.
    var band: CGFloat

    struct Stand: Equatable {
        var y: CGFloat
        var scale: CGFloat
        var opacity: Double
    }

    /// How much of the words and of the date to show. The next sheet lies over this one, and writing seen
    /// through writing can't be read, so each goes as soon as the gap between the two is too small for it.
    func legibility(at y: CGFloat, room: CGFloat) -> (words: Double, date: Double) {
        let gap = stand(at: y + room, room: band).y - stand(at: y, room: room).y
        return (smoothstep(0.79, 0.855, gap / room), smoothstep(0.36, 0.46, gap / band) * stand(at: y, room: room).opacity)
    }

    /// - Parameter y: Where plain scrolling would put the sheet.
    /// - Parameter room: How much of this sheet shows when it's at rest.
    func stand(at y: CGFloat, room: CGFloat) -> Stand {
        if y < top {
            let sunk = (top - y) / room
            return Stand(
                y: top - 11 * (1 - exp(-sunk * 1.6)), scale: 1 - 0.07 * min(1.4, sunk),
                opacity: 1 - smoothstep(0.75, 1.25, sunk)
            )
        }
        let start = height * 0.735
        guard y > start else { return Stand(y: y, scale: 1, opacity: 1) }
        let reach = height * 0.18
        let along = (y - start) / reach
        return Stand(
            y: start + reach * (1 - exp(-along)), scale: 1 + 0.012 * min(2, along),
            opacity: 1 - smoothstep(0.8, 3.4, along)
        )
    }
}

/// The days, as sheets.
struct SheetStack: View {
    let model: PagesViewModel
    let content: PagesContent
    let root: RootViewModel
    let screen: CGSize
    let top: CGFloat
    /// Which sheet is at the top of the pile.
    @Binding var focus: Int
    /// How far the pile has been pulled down past its rest.
    @Binding var pull: CGFloat
    let fingers: Fingers

    /// The room one sheet takes up in the pile, and today's, before they grow with the type.
    static let band: CGFloat = 130
    static let largeBand: CGFloat = 318

    @ScaledMetric(relativeTo: .title3) private var band = Self.band
    @ScaledMetric(relativeTo: .title) private var largeBand = Self.largeBand
    @ScaledMetric(relativeTo: .title) private var questionBand: CGFloat = 214
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.move) private var move
    @Environment(\.dynamicTypeSize) private var typeSize

    private nonisolated static let space = "pile"
    /// The scroll view runs on below the screen, so sheets in the fan exist before they're needed.
    private static let overrun: CGFloat = 460
    static let pullToWrite: CGFloat = 78

    var body: some View {
        let path = SheetPath(top: top, height: screen.height, band: band)
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(content.sheets) { sheet in
                    switch sheet {
                    case .open(let draft): openRow(draft, path)
                    case .day(let page): dayRow(page, path)
                    case .echo(let echo): echoRow(echo, path)
                    }
                }
            }
            .background { GeometryReader { proxy in follow(proxy.frame(in: .named(Self.space)).minY) } }
            .padding(.top, top)
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Self.overrun + max(140, screen.height - top - band * 2.4))
        }
        .coordinateSpace(.named(Self.space))
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(PileRest(large: firstRoom, band: band))
        .modifier(PullRelease(pull: pull, threshold: Self.pullToWrite, release: startWriting))
        .frame(height: screen.height + Self.overrun)
        .frame(height: screen.height, alignment: .top)
    }

    /// Not at the end of a pinch that drifted down.
    private func startWriting() { fingers.tap { root.write(prompt: content.draft?.prompt ?? model.prompt, from: .pull(pull)) } }

    /// The room for words on a sheet.
    private var width: CGFloat { screen.width - Space.margin * 2 - 8 }

    // MARK: Rows

    private func dayRow(_ page: DayPages, _ path: SheetPath) -> some View {
        let isLarge = page.day == content.today && content.draft == nil
        let isFresh = root.freshEntry.map { id in page.entries.contains { $0.id == id } } ?? false
        return Button { fingers.tap { root.read(.day(page.day)) } } label: {
            sheet(mood: page.mood, room: isLarge ? largeBand : band, isFresh: isFresh, path) { part in
                DaySheetWords(
                    page: page, today: content.today, timeZone: model.timeZone, width: width, isLarge: isLarge, isFresh: isFresh, part: part
                )
            }
        }
        .buttonStyle(PressButtonStyle())
        .animation(Motion.calmed(Motion.light, reduceMotion), value: isFresh)
        .accessibilityElement(children: .combine)
        // Said once and in full. On screen the words are drawn twice and cut to fit.
        .accessibilityLabel(spoken(page))
        .accessibilityHint("Opens the day")
        .accessibilityActions {
            if let entry = page.entries.first {
                Button("Edit") { root.edit(entry) }
                Button("Delete") { Task { await root.delete(entry) } }
            }
        }
    }

    private func spoken(_ page: DayPages) -> String {
        let others = page.entries.count - 1
        return Spoken.sentences(
            DayText.relative(page.day, to: content.today), page.mood?.name, page.entries.first?.text,
            others < 1 ? nil : others == 1 ? "1 more page" : "\(others) more pages"
        )
    }

    private func echoRow(_ echo: Echo, _ path: SheetPath) -> some View {
        Button { fingers.tap { root.read(.entry(echo.entry.id)) } } label: {
            sheet(mood: echo.entry.mood, room: band, path) { part in
                SheetWords(
                    title: echo.ago.prefix(1).uppercased() + echo.ago.dropFirst(), words: echo.entry.text, style: .aside, lines: 2,
                    width: width, part: part
                )
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Spoken.sentences(echo.ago, echo.entry.mood.name, echo.entry.text))
        .accessibilityHint("Opens the page")
    }

    private func openRow(_ draft: Draft?, _ path: SheetPath) -> some View {
        Button { fingers.tap { root.write(prompt: draft?.prompt ?? model.prompt) } } label: {
            sheet(mood: draft?.mood, room: firstRoom, path) { part in
                if let draft {
                    SheetWords(
                        title: "Unfinished", words: draft.trimmedText.isEmpty ? "A page with a mood and no words yet" : draft.trimmedText,
                        style: .headline, lines: 4, width: width, action: "Keep writing", part: part
                    )
                } else {
                    SheetWords(title: "Today", words: model.prompt, style: .question, lines: 3, width: width, isSoft: true, action: "Write", part: part)
                        .id(model.prompt)
                        .transition(.haze)
                }
            }
        }
        .buttonStyle(PressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(draft.map { Spoken.sentences("Unfinished page", $0.trimmedText) } ?? Spoken.sentences("Today", model.prompt))
        .accessibilityHint(draft == nil ? "Starts a page" : "Keeps writing")
        .overlay(alignment: isStacked ? .bottomLeading : .bottomTrailing) {
            if draft == nil {
                Button("Another question") { fingers.tap { move(Motion.settle) { model.swapPrompt() } } }
                    .buttonStyle(TextButtonStyle(isQuiet: true))
                    .padding(.horizontal, Space.margin - Space.gutter + 4)
                    .padding(.bottom, Space.small)
                    .opacity(focus == 0 ? 1 : 0)
            }
        }
    }

    private func sheet(mood: Mood?, room: CGFloat, isFresh: Bool = false, _ path: SheetPath, @ViewBuilder words: (SheetPart) -> some View) -> some View {
        ZStack(alignment: .top) {
            SheetSurface(mood: mood, isFresh: isFresh)
                // Ends just short of where the sheet after next begins, so its far edge shows through one layer.
                .frame(height: room + band - 9)
                .visualEffect { content, proxy in
                    let y = proxy.frame(in: .named(Self.space)).minY
                    let stand = path.stand(at: y, room: room)
                    return content
                        .scaleEffect(stand.scale, anchor: .top)
                        .opacity(stand.opacity)
                        .offset(y: stand.y - y)
                }
            words(.writing).visualEffect { content, proxy in
                let y = proxy.frame(in: .named(Self.space)).minY
                let stand = path.stand(at: y, room: room)
                return content
                    .scaleEffect(stand.scale, anchor: .top)
                    .opacity(path.legibility(at: y, room: room).words)
                    .offset(y: stand.y - y)
            }
            words(.date).visualEffect { content, proxy in
                let y = proxy.frame(in: .named(Self.space)).minY
                let stand = path.stand(at: y, room: room)
                return content
                    .scaleEffect(stand.scale, anchor: .top)
                    .opacity(path.legibility(at: y, room: room).date)
                    .offset(y: stand.y - y)
            }
        }
        .frame(height: room, alignment: .top)
        .contentShape(Rectangle())
    }

    // MARK: Following the finger

    /// The first sheet is a draft, a question or today's page, and each needs a different amount of room.
    /// Large type puts the two buttons under a question one above the other.
    private var isStacked: Bool { typeSize.isAccessibilitySize }

    private var firstRoom: CGFloat {
        if content.draft != nil { return largeBand }
        return content.hasToday ? largeBand : questionBand + (isStacked ? 36 : 0)
    }

    private func follow(_ minY: CGFloat) -> some View {
        Color.clear
            .onChange(of: minY, initial: true) { _, y in
                let pulled = max(0, y - top)
                if pulled != pull { pull = pulled }
                let next = sheetOnTop(scrolled: top - y)
                if next != focus { focus = next }
            }
    }

    /// The sheet counts as on top from halfway through the one before.
    private func sheetOnTop(scrolled: CGFloat) -> Int {
        let first = firstRoom
        guard scrolled > first / 2 else { return 0 }
        return 1 + max(0, Int((scrolled - first / 2) / band))
    }
}

/// Lets a scroll end only with a sheet squarely on top, so the pile never rests half-way through a sentence.
private struct PileRest: ScrollTargetBehavior {
    let large: CGFloat
    let band: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let y = target.rect.minY
        guard y > 0 else { return }
        target.rect.origin.y = y < large ? (y < large / 2 ? 0 : large) : large + ((y - large) / band).rounded() * band
    }
}

/// Starts a page when the pile is let go past the threshold.
///
/// Knowing when the finger lifts needs iOS 18. Before that the page starts as soon as the pull is a good way past
/// the threshold, further than a flick can carry it.
private struct PullRelease: ViewModifier {
    let pull: CGFloat
    let threshold: CGFloat
    let release: () -> Void

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 18, *) {
                content.onScrollPhaseChange { old, new in
                    if old == .interacting, new != .interacting, pull > threshold { release() }
                }
            } else {
                content.onChange(of: pull > threshold * 1.6) { _, isFar in if isFar { release() } }
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pull > threshold) { _, isPast in isPast }
    }
}
