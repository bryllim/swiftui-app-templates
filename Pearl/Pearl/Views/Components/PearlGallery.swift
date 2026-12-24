#if DEBUG
import SwiftUI

/// Every state of the pearl on one page, large and small. Opened with `-screen pearl`.
struct PearlGallery: View {
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 64) {
                ForEach(PearlMood.allCases, id: \.self) { mood in
                    VStack(spacing: 40) {
                        LivingPearl(mood: mood, isDescribed: true).frame(width: 240)
                        HStack(spacing: 20) {
                            PearlSphere(light: mood.light, isResting: false).frame(width: 28)
                            Text(mood.rawValue.capitalized).typeStyle(.label)
                        }
                    }
                }
            }
            .padding(.vertical, 60)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Palette.ink)
        .background { Rectangle().fill(Palette.ground).ignoresSafeArea() }
    }
}

#Preview("Pearl") { PearlGallery() }
#endif
