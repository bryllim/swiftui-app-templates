import SwiftUI

/// Everything written on the sand at home. The time and what it is for stay where they are through a
/// whole session; the rest leaves when it starts.
struct HomeWords: View {
    var model: FocusViewModel
    var router: Router
    var content: HomeContent
    var layout: StageLayout
    var phase: FocusPhase
    var isHelpShown: Bool
    var onChooseProject: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    /// The foot of the figures.
    private var belowTime: CGFloat { layout.timeCentre + layout.timeReach + 10 }

    var body: some View {
        ZStack {
            if phase == .setting {
                header.transition(.blurFade)
            } else if let finish = model.finish {
                note(finish.session).transition(.blurFade)
            }
            TimeText(size: layout.timeSize, minutes: model.finish.map(\.session.minutes) ?? model.dial.minutes,
                     running: model.running, time: model.time)
                .position(x: layout.size.width / 2, y: layout.timeCentre)
            // Both grow away from what they belong to: the line down from the time, the foot up from the edge.
            // Nothing is ever left out. Where the text is too large for the two, they scroll.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 0) {
                    line
                    Spacer(minLength: 0)
                    foot.frame(minHeight: phase == .finished ? 56 : Metrics.barHeight)
                }
                // The help goes away by itself, so it should be seen without scrolling if it can be at all.
                VStack(spacing: 0) { line; foot }.padding(.top, -10)
                ScrollView {
                    VStack(spacing: Metrics.small) { line; foot }.padding(.vertical, Metrics.small).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.visible)
                .fadingEdges(top: 10, bottom: 14)
            }
            .padding(.top, belowTime)
            .padding(.bottom, layout.safeBottom + 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(environment.motion(Motion.settle), value: phase)
    }

    /// How much today has had.
    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                if content.minutesToday > 0 {
                    Text(Wording.duration(content.minutesToday)).textStyle(.title).foregroundStyle(palette.text.color)
                }
                Text(Wording.today(minutes: content.minutesToday, aim: content.dailyAim))
                    .textStyle(.caption).foregroundStyle(palette.textQuiet.color)
            }
            .layOnSand(palette)
            .accessibilityElement(children: .combine)
            Spacer(minLength: Metrics.medium)
            IconButton(icon: .sliders, label: Place.settings.title) {
                withAnimation(environment.motion(Motion.settle)) { router.place = .settings }
            }
            .padding(.trailing, -10)
            .padding(.top, -6)
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, layout.safeTop + 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// What it is for. Before a session it is a button; during one it is only a fact.
    private var line: some View {
        VStack(spacing: 0) { lines }
    }

    @ViewBuilder
    private var lines: some View {
        switch phase {
        case .setting:
            Button(action: onChooseProject) {
                HStack(spacing: 6) {
                    Text(content.project.name).textStyle(.title).multilineTextAlignment(.center)
                    IconView(.down, size: 16).opacity(0.7)
                }
                .foregroundStyle(palette.text.color)
                .layOnSand(palette)
                .padding(.horizontal, Metrics.medium)
                .frame(minHeight: Metrics.target)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Working on \(content.project.name)")
            .accessibilityHint("Changes what the session is for")
            .transition(.blurFade)
        case .working, .paused, .resting:
            Text(phase == .resting ? "Break" : phase == .paused ? "Paused" : model.project?.name ?? "")
                .textStyle(.title).foregroundStyle(palette.textQuiet.color).layOnSand(palette)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Metrics.margin)
                .frame(minHeight: Metrics.target)
                .id(phase)
                .transition(.blurFade)
        case .finished:
            if let finish = model.finish {
                Text(Wording.finished(minutes: finish.session.minutes, project: finish.project.name, isFull: finish.session.isFull))
                    .textStyle(.body).foregroundStyle(palette.textQuiet.color).multilineTextAlignment(.center).layOnSand(palette)
                    .padding(.horizontal, Metrics.margin)
                    .padding(.top, 4)
                    .transition(.blurFade)
            }
        }
    }

    /// What was written about the session, or a place to write it. It has the corner where today's total was,
    /// so that under the time there is only what comes next.
    private func note(_ session: Session) -> some View {
        Button { router.sheet = .note(session.id) } label: {
            Text(session.note.isEmpty ? "Add a note" : session.note).textStyle(.body).lineLimit(2).multilineTextAlignment(.leading)
                .foregroundStyle(palette.text.color)
                .layOnSand(palette)
                .frame(minWidth: Metrics.target, minHeight: Metrics.target, alignment: .leading)
        }
        .buttonStyle(PressStyle())
        .accessibilityHint(session.note.isEmpty ? "" : "Changes the note")
        .padding(.horizontal, Metrics.margin)
        .padding(.top, layout.safeTop)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var foot: some View {
        switch phase {
        case .setting:
            BottomBar(router: router, pebble: content.project.stone) { Task { await model.start() } }
                .transition(.blurFade)
        case .working, .paused, .resting:
            Text(help).textStyle(.caption).foregroundStyle(palette.textQuiet.color).layOnSand(palette)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Metrics.margin)
                .opacity(isHelpShown || phase == .paused ? 1 : 0)
                .transition(.blurFade)
        case .finished:
            if let finish = model.finish {
                let rest = Button("\(finish.restMinutes) minute break") { Task { await model.startRest() } }.buttonStyle(PrimaryButtonStyle())
                let done = Button("Done") { model.dismissFinish() }.buttonStyle(TextButtonStyle())
                ViewThatFits {
                    HStack(spacing: Metrics.small) { done; rest }
                    VStack(spacing: 0) { rest; done }
                }
                .transition(.blurFade)
            }
        }
    }

    private var help: String {
        switch phase {
        case .paused: "Tap the stone to carry on. Hold it to end."
        case .resting: "Hold the stone to end the break."
        default: "Tap the stone to pause. Hold it to end."
        }
    }
}
