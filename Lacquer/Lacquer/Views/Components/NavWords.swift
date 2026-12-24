import SwiftUI

/// The places in the app. Written out, along the top, where a record shop would have its signs.
enum Place: String, CaseIterable, Identifiable {
    case shelf = "Shelf", mixes = "Mixes", listening = "Listening"
    var id: String { rawValue }
}

struct NavWords<Trailing: View>: View {
    @Binding var place: Place
    var layout: StageLayout
    @ViewBuilder var trailing: Trailing

    @Environment(\.palette) private var palette
    @Environment(\.self) private var environment

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Place.allCases) { item in
                Button { withAnimation(environment.motion(Motion.fade)) { place = item } } label: {
                    Text(item.rawValue).type(.nav).foregroundStyle(item == place ? palette.ink : palette.quiet).fixedSize()
                        .padding(.trailing, 22).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(item == place ? .isSelected : [])
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.leading, StageLayout.margin)
        .padding(.trailing, StageLayout.margin - 10)
        .padding(.top, layout.top + 2)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}
