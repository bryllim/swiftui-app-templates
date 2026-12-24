import SkyEngine
import SwiftUI

/// What an empty or failed page says: the cloud, a sentence, and room for the button that the page puts under them.
struct Message: View {
    var mood: Portrait.Mood
    var title: String
    var text: String

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    CloudMark(mood: mood, width: 250).frame(maxWidth: .infinity).padding(.bottom, 22)
                    Text(title).typeStyle(.title).accessibilityAddTraits(.isHeader)
                    Text(text).typeStyle(.body)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Metrics.margin)
                .padding(.vertical, 40)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }
}
