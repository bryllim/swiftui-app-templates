import SwiftUI

/// The cuts and body tones a deck can have, each shown as the stone it would be.
struct StoneChooser: View {
    @Binding var stone: StoneChoice

    @Environment(\.palette) private var palette
    @Environment(\.haptics) private var haptics
    @Environment(\.self) private var environment

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            row("Cut", StoneChoice.Cut.allCases, chosen: stone.cut, name: Wording.cut) { stone.cut = $0 } look: { cut in
                StoneChoice(cut: cut, body: stone.body, seed: stone.seed)
            }
            row("Body", StoneChoice.Body.allCases, chosen: stone.body, name: Wording.body) { stone.body = $0 } look: { body in
                StoneChoice(cut: stone.cut, body: body, seed: stone.seed)
            }
        }
    }

    private func row<Value: Hashable>(_ title: String, _ values: [Value], chosen: Value, name: @escaping (Value) -> String,
                                      choose: @escaping (Value) -> Void, look: @escaping (Value) -> StoneChoice) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(values, id: \.self) { value in
                    let isChosen = value == chosen
                    Button {
                        guard !isChosen else { return }
                        haptics?.tick()
                        withAnimation(environment.motion(Motion.settle)) { choose(value) }
                    } label: {
                        VStack(spacing: 7) {
                            StoneView(look: StoneLook(choice: look(value), share: 1, mood: isChosen ? .studying : .waiting, isMark: true),
                                      diameter: 44, castsLight: false, isTouchable: false, entrance: .zero)
                            Text(name(value)).textStyle(.small)
                                .foregroundStyle((isChosen ? palette.text : palette.textQuiet).color)
                                .fixedSize()
                            CutRectangle(corner: 1).fill(palette.text.color).frame(width: 18, height: 2).opacity(isChosen ? 1 : 0)
                        }
                        .frame(width: 70)
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(name(value))
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.horizontal, Metrics.margin - 12)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .padding(.horizontal, -Metrics.margin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
