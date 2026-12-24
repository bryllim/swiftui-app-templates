import SwiftUI

/// What the next session is for: the names, large, over the sand, each beside its own stone.
struct ProjectChooser: View {
    var projects: [ProjectLine]
    var chosen: Project.ID
    var onChoose: (Project.ID) -> Void
    var onNew: () -> Void
    var onDismiss: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(projects) { line in
                        Button { onChoose(line.id) } label: {
                            ProjectRow(name: line.project.name, detail: Wording.aim(minutes: line.minutesToday, aim: line.project.dailyAim),
                                       pebble: line.project.stone, mood: line.id == chosen ? .working : .settled, isLarge: true)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(line.project.name)
                        .accessibilityValue(Wording.spokenAim(minutes: line.minutesToday, aim: line.project.dailyAim))
                        .accessibilityAddTraits(line.id == chosen ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { onChoose(line.id) }
                    }
                    Button(action: onNew) {
                        HStack(spacing: 22) {
                            IconView(.plus, size: 24).frame(width: 48)
                            Text("New project").textStyle(.title)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(palette.textQuiet.color)
                        .layOnSand(palette)
                        .frame(minHeight: 64)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                }
                .padding(.horizontal, Metrics.margin)
                // In the middle while they fit, from the top once they do not.
                .frame(minHeight: proxy.size.height)
                .background { Color.clear.contentShape(.rect).onTapGesture(perform: onDismiss) }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
