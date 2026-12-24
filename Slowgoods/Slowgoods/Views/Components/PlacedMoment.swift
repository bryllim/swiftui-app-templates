import SwiftUI

/// The order is placed. The light on the ball comes apart into its colours.
struct PlacedMoment: View {
    let order: Order
    /// The customer changed something after this had already gone through.
    var isEarlierTry = false
    let follow: () -> Void
    let close: () -> Void
    @State private var isShown = false
    @Environment(\.motion) private var motion

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 40)
                    SteelBall(mood: .split, size: min(proxy.size.width * 0.62, 280)).frame(maxWidth: .infinity)
                    Spacer(minLength: 40)
                    VStack(alignment: .leading, spacing: 10) {
                        DisplayText("Order placed", style: .display)
                        Text(message).type(.body).foregroundStyle(.typeSoft).fixedSize(horizontal: false, vertical: true)
                    }
                    .modifier(BlurFade(isAway: !isShown))
                    Button("Follow this order", action: follow).buttonStyle(PrimaryButtonStyle()).padding(.top, 32)
                    Button("Back to the shop", action: close).buttonStyle(TextButtonStyle()).frame(maxWidth: .infinity).padding(.top, 8)
                }
                .foregroundStyle(.type)
                .padding(20)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(.ground)
        .onAppear { withAnimation(motion(Motion.settle.delay(0.3))) { isShown = true } }
    }

    private var message: String {
        guard isEarlierTry else { return "\(order.title). \(arrival)" }
        return "Your first try had already gone through, so what you changed after it is not included. \(order.title), \(sent). \(arrival)"
    }

    /// Everything that could have been changed, as it was placed.
    private var sent: String {
        order.delivery == .collect ? "to be collected by \(order.address.name)" : "\(order.delivery.name.lowercased()) delivery to \(order.address.name), \(order.address.street), \(order.address.postcode) \(order.address.town)"
    }

    private var arrival: String {
        let dates = order.delivery.arrival(from: order.placedAt).dayText
        return order.delivery == .collect ? "Ready to collect from \(dates)." : "Arrives \(dates)."
    }
}

#Preview("Placed") {
    if let order = ShopFile.seeded().orders.first { PlacedMoment(order: order, follow: {}, close: {}) }
}
