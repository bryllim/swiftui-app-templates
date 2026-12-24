import SwiftUI

/// The clean sheet under the pile, uncovered by pulling down, which is already the page about to be written.
///
/// The question on it stands exactly where it will stand once the page is open, and the sheet widens as it's
/// pulled. Letting go only finishes what the finger began.
struct PulledSheet: View {
    let pull: CGFloat
    let question: String
    let screen: CGSize
    let top: CGFloat
    @Shades private var shades

    /// The uncovered part of the sheet. The page grows out of this when the finger lifts.
    static func frame(pull: CGFloat, top: CGFloat, width: CGFloat) -> CGRect {
        let gutter = Space.gutter * (1 - smoothstep(0, SheetStack.pullToWrite * 2, pull))
        return CGRect(x: gutter, y: top, width: width - gutter * 2, height: pull + 34)
    }

    var body: some View {
        if pull > 0 {
            let frame = Self.frame(pull: pull, top: top, width: screen.width)
            let isFar = pull > SheetStack.pullToWrite
            SheetSurface()
                .frame(width: frame.width, height: 420)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: Space.small) {
                        Text(question)
                            .typeset(.aside)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.trailing, 48)
                        Text("Let go to write")
                            .typeset(.caption)
                            .opacity(isFar ? 1 : 0)
                            .animation(Motion.quick, value: isFar)
                    }
                    .foregroundStyle(shades.soft)
                    .frame(width: screen.width - Space.margin * 2, alignment: .leading)
                    .padding(.top, ComposePage.questionTop + ComposeScreen.bar - PagesScreen.header)
                    .padding(.leading, Space.margin - frame.minX)
                    .opacity(smoothstep(14, 52, pull))
                }
                .opacity(min(1, pull / 24))
                .offset(x: frame.minX, y: top)
                .frame(width: screen.width, height: screen.height, alignment: .topLeading)
                .accessibilityHidden(true)
        }
    }
}
