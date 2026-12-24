import SwiftUI

/// Every session, down a rule marked in days: a long mark for a day you trained, a short one for each you did not.
struct LogScreen: View {
    let viewModel: LogViewModel
    var version = 0
    var open: (Session.ID) -> Void = { _ in }
    var changed: () -> Void = {}
    var goToStart: () -> Void = {}
    var startOver: () -> Void = {}
    @State private var openRow: Session.ID?
    @Environment(\.palette) private var palette
    @Environment(\.motion) private var motion
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpoken

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                LogSkeleton()
            case .empty:
                EmptyPanel(title: "Nothing logged yet", message: "Every session you finish is kept here, set by set.",
                           state: .cold, actionTitle: "Go to today", action: goToStart)
            case .failed(let failure):
                FailurePanel(failure: failure, retry: { await viewModel.load() }, startOver: startOver)
            case .loaded(let content):
                loaded(content)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { undoBar }
        .animation(motion.settle, value: viewModel.deleted?.id)
        .animation(motion.settle, value: viewModel.notice)
        .foregroundStyle(palette.ink.color)
        .task(id: version) { await viewModel.load() }
    }

    private func loaded(_ content: LogContent) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(content.months) { month in
                    header(month, content: content)
                    ForEach(month.entries) { entry in
                        SwipeToDelete(isOpen: openRow == entry.id, setOpen: { openRow = $0 ? entry.id : nil }, delete: { await delete(entry.id) }) {
                            LogEntry(session: entry.session, records: content.recordCounts[entry.id] ?? 0,
                                     share: entry.session.volumeInKilograms / max(content.mostKilograms, 1),
                                     unit: content.preferences.unit, calendar: viewModel.calendar) {
                                if openRow == nil { open(entry.id) } else { openRow = nil }
                            }
                        }
                        DaysOff(count: entry.daysOff)
                    }
                    .transition(.opacity)
                    Color.clear.frame(height: 40)
                }
            }
            .padding(.top, 14)
            .animation(motion.move, value: content.months)
        }
        .scrollIndicators(.hidden)
    }

    private func header(_ month: TrainingMonth, content: LogContent) -> some View {
        let calendar = viewModel.calendar, unit = content.preferences.unit
        // The year is only worth the space when it is not this one.
        let isThisYear = calendar.isDate(month.start, equalTo: viewModel.now, toGranularity: .year)
        let title = DayFormat.month(month.start, calendar: calendar) + (isThisYear ? "" : " \(DayFormat.year(month.start, calendar: calendar))")
        let count = month.entries.count
        return VStack(alignment: .leading, spacing: 5) {
            Text(title).type(.display).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
            Text("\(count) \(count == 1 ? "session" : "sessions"), \(WeightFormat.total(kilograms: month.volumeInKilograms, in: unit)) \(unit.symbol)")
                .type(.label).foregroundStyle(palette.inkSoft.color)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }

    // MARK: Deleting

    private func delete(_ id: Session.ID) async -> Bool {
        openRow = nil
        guard await viewModel.delete(id) else { return false }
        changed()
        AccessibilityNotification.Announcement("Session deleted. Undo is at the bottom of the screen.").post()
        return true
    }

    @ViewBuilder private var undoBar: some View {
        if viewModel.deleted != nil || viewModel.notice != nil {
            VStack(spacing: 0) {
                if let notice = viewModel.notice { NoticeLine(text: notice) }
                if let deleted = viewModel.deleted {
                    HStack(spacing: 12) {
                        Text("\(deleted.name) deleted").type(.label).lineLimit(2)
                        Spacer(minLength: 0)
                        TextButton(title: "Undo", icon: .undo) {
                            Task { if await viewModel.undoDelete() { changed() } }
                        }
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .background(palette.raised.color, in: .rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(palette.edge), .clear], startPoint: .top, endPoint: .center))
            }
            .shadow(color: .black.opacity(palette.isBright ? 0.1 : 0.5), radius: 18, y: 8)
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
            .transition(motion.replacement)
            .task(id: viewModel.deleted?.id) {
                // Long enough to notice a slip, and longer for anyone who has to find the button by ear.
                try? await Task.sleep(for: .seconds(isSpoken ? 30 : 6))
                if !Task.isCancelled { viewModel.forgetDeleted() }
            }
        }
    }
}

/// One session: the day on the rule, what it was, and how much was moved as a length.
private struct LogEntry: View {
    let session: Session
    let records: Int
    /// Volume as a share of the biggest session in the log.
    let share: Double
    let unit: WeightUnit
    let calendar: Calendar
    let open: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let volume = Text(WeightFormat.total(kilograms: session.volumeInKilograms, in: unit))
        Button(action: open) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: isLarge ? 14 : 0) {
                    Text("\(calendar.component(.day, from: session.startedAt))").type(.total)
                        .frame(minWidth: 42, alignment: .leading)
                        .overlay(alignment: .leading) { mark }
                    Text(session.name).type(.row).lineLimit(isLarge ? 3 : 2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: isLarge ? 0 : 12)
                    if !isLarge { volume.type(.total).lineLimit(1) }
                }
                VStack(alignment: .leading, spacing: 11) {
                    HStack(spacing: 0) {
                        Text("\(DayFormat.weekday(session.startedAt, calendar: calendar)), \(DurationFormat.words(session.duration))")
                        if !isLarge {
                            Spacer(minLength: 8)
                            if records > 0 { recordsText }
                        }
                    }
                    if isLarge {
                        volume.type(.total).foregroundStyle(palette.ink.color)
                        if records > 0 { recordsText }
                    }
                    MeasuredLength(share: share, isHot: records > 0)
                }
                .type(.label).foregroundStyle(palette.inkSoft.color)
                .padding(.leading, isLarge ? 0 : 42)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.name), \(DayFormat.full(session.startedAt, calendar: calendar))")
        .accessibilityValue("\(WeightFormat.total(kilograms: session.volumeInKilograms, in: unit)) \(unit.name.lowercased()), "
            + DurationFormat.words(session.duration) + (records > 0 ? ", \(recordCount)" : ""))
        .accessibilityHint("Opens what you did")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
    }

    private var recordCount: String { records == 1 ? "1 record" : "\(records) records" }
    private var recordsText: some View { Text(recordCount).foregroundStyle(palette.ink.color) }

    /// The same mark that finds a lift on Today, here cut into the edge of the page.
    private var mark: some View {
        Capsule().fill(palette.ink.color).frame(width: 16, height: 2).offset(x: -26)
    }
}

/// A length on a fine line. The end is hot if the session broke a record.
private struct MeasuredLength: View {
    let share: Double
    let isHot: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        Canvas { context, size in
            let y = size.height / 2, end = max(size.width * min(share, 1), 3)
            context.fill(Path(CGRect(x: 0, y: y - 0.25, width: size.width, height: 0.5)), with: .color(palette.rule.color))
            context.fill(Path(CGRect(x: 0, y: y - 1, width: end, height: 2)), with: .color(palette.ink.color.opacity(0.55)))
            if isHot {
                let start = max(end - 46, 0)
                let heat = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [Heat.color(0.4).opacity(0), Heat.color(0.55), Heat.color(palette.isBright ? 0.7 : 0.92)]),
                    startPoint: CGPoint(x: start, y: y), endPoint: CGPoint(x: end, y: y))
                var glow = context
                glow.addFilter(.blur(radius: 3))
                glow.fill(Path(CGRect(x: start, y: y - 2.5, width: end - start, height: 5)), with: heat)
                context.fill(Path(CGRect(x: end - 30, y: y - 1, width: 30, height: 2)), with: heat)
            }
            context.fill(Path(CGRect(x: end - 1, y: y - 4, width: 1.5, height: 8)), with: .color(palette.ink.color))
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// A short mark on the edge of the page for every day without training.
private struct DaysOff: View {
    let count: Int
    @Environment(\.palette) private var palette

    var body: some View {
        // Past three weeks the exact number stops meaning anything.
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<min(count, 21), id: \.self) { _ in
                Rectangle().fill(palette.ink.color.opacity(0.3)).frame(width: 7, height: 1)
            }
        }
        .padding(.vertical, count > 0 ? 3 : 0)
        .accessibilityHidden(true)
    }
}

private struct LogSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Bone(width: 230, height: 34)
            Bone(width: 180, height: 14).padding(.top, 12).padding(.bottom, 32)
            ForEach([150.0, 190, 120, 170, 140], id: \.self) { width in
                HStack(spacing: 18) { Bone(width: 24, height: 18); Bone(width: width, height: 18); Spacer(); Bone(width: 60, height: 18) }
                Bone(width: 120, height: 12).padding(.leading, 42).padding(.top, 10)
                Bone(height: 2).padding(.leading, 42).padding(.top, 16).padding(.bottom, 40)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .loading()
    }
}

#Preview("Populated") { LogScreen(viewModel: LogViewModel(context: .demo())).background { Ground() } }
#Preview("Loading") { LogScreen(viewModel: LogViewModel(context: .demo(.loading))).background { Ground() } }
#Preview("Empty") { LogScreen(viewModel: LogViewModel(context: .demo(.empty))).background { Ground() } }
#Preview("Error") { LogScreen(viewModel: LogViewModel(context: .demo(.error))).background { Ground() } }
