import SwiftUI

/// What an empty or failed screen shows: the record, standing where a record would be, a sentence, and one way on.
struct StateMessage: View {
    var mood: RecordMood
    var title: String
    var message: String
    var action: String
    var layout: StageLayout
    /// What went wrong, if something did. It decides whether trying again is the only way on.
    var failure: LoadFailure?
    /// How far it has been read, so that the room can go up with it.
    @Binding var scroll: CGFloat
    var perform: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.startOver) private var startOver

    var body: some View {
        let size = layout.shelfRadius * 2.28, isStanding = mood == .sleeved
        ScrollView {
            ZStack(alignment: .top) {
                RecordMascot(mood: mood, size: size)
                    .position(x: layout.size.width / 2, y: isStanding ? layout.floor - size * 0.35 : layout.facing.y + size * 0.06)
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).type(.title).foregroundStyle(palette.ink).accessibilityAddTraits(.isHeader)
                    Text(failure?.message ?? message).type(.body).foregroundStyle(palette.quiet).lineSpacing(3)
                    PrimaryButton(title: action, action: perform).padding(.top, 18)
                    if failure == .damaged { WordButton(title: "Start a new library", action: startOver) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, StageLayout.margin)
                .padding(.top, layout.titleTop)
                .padding(.bottom, layout.bottom + 90)
            }
            .frame(minHeight: layout.size.height, alignment: .top)
            .background(alignment: .top) {
                Color.clear.frame(height: 0).onGeometryChange(for: CGFloat.self, of: { -$0.frame(in: .named("message")).minY }) { scroll = $0 }
            }
        }
        .coordinateSpace(.named("message"))
        .onDisappear { scroll = 0 }
        // It only moves when the words are too large to fit.
        .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollClipDisabled()
        .frame(width: layout.size.width, height: layout.size.height)
    }
}

/// Pages go up behind the words at the top, so the light goes down there first.
struct TopFade: View {
    var layout: StageLayout
    var scroll: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        LinearGradient(stops: [.init(color: palette.ground, location: 0.62), .init(color: palette.ground.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
            .frame(height: layout.top + 76).frame(maxHeight: .infinity, alignment: .top)
            .opacity(min(max(Double(scroll) / 36, 0), 1)).allowsHitTesting(false)
    }
}

private struct StartOverKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable () -> Void = {}
}

extension EnvironmentValues {
    /// Asks whether to put a damaged library aside and begin a new one.
    var startOver: @MainActor @Sendable () -> Void {
        get { self[StartOverKey.self] }
        set { self[StartOverKey.self] = newValue }
    }
}
