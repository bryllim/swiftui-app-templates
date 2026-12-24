import SwiftUI

/// The way round the app: two words, and between them the glass, which opens a new page.
struct WritingBar: View {
    @Binding var place: Place
    /// The mood of whatever is on screen, so the glass holds the same light as the air around it.
    let blend: MoodBlend
    let write: () -> Void

    @Shades private var shades
    @Environment(\.move) private var move
    @Environment(\.colorScheme) private var scheme

    static let height: CGFloat = 92

    var body: some View {
        HStack(spacing: 0) {
            link("Pages", .pages)
            Button(action: write) {
                GlassDrop(poise: .writing(blend), size: 124, place: MapPoint(x: 0.5, y: 0.92))
                    .overlay {
                        Icon(.write, size: 25).foregroundStyle(shades.strong).offset(y: -4)
                    }
                    .frame(width: 92, height: Self.height)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassButtonStyle())
            .accessibilityLabel("Write a page")
            link("Patterns", .patterns)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Space.small)
        .frame(maxWidth: 380)
        .frame(maxWidth: .infinity)
        .background {
            // At night the horizon is at its brightest right behind these words.
            if scheme == .dark {
                LinearGradient(colors: [.black.opacity(0), .black.opacity(0.34)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6))
                    .padding(.top, -Space.wide)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }

    private func link(_ title: String, _ destination: Place) -> some View {
        let isHere = place == destination
        return Button { move(Motion.settle) { place = destination } } label: {
            Text(title)
                .typeset(.label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isHere ? shades.strong : shades.strong.opacity(0.78))
                .overlay(alignment: .bottom) {
                    Circle().fill(shades.strong).frame(width: 4, height: 4).opacity(isHere ? 1 : 0).offset(y: 9)
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(FadeButtonStyle())
        .accessibilityAddTraits(isHere ? [.isSelected] : [])
    }
}

/// Glass pressed: it flattens a little and springs back.
private struct GlassButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(Motion.glass, value: configuration.isPressed)
    }
}
