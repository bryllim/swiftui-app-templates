import SwiftUI

/// The ball, a few words, and something to do about it. Used wherever a screen is empty or in trouble.
struct StatePanel: View {
    let mood: BallMood
    /// Nil where the page already says it in large type, as Search does. The panel then keeps small enough to clear a keyboard.
    var title: String?
    let message: String
    var actionTitle: String?
    var action: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SteelBall(mood: mood, size: title == nil ? 112 : 176)
                .frame(maxWidth: .infinity)
                .padding(.top, title == nil ? 28 : 92)
                .padding(.bottom, title == nil ? 44 : 84)
            if let title { DisplayText(title, style: .word).padding(.bottom, 10) }
            Text(message)
                .type(.body)
                .foregroundStyle(.typeSoft)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330, alignment: .leading)
            if let actionTitle {
                Button(actionTitle, action: action)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 32)
            }
        }
        .foregroundStyle(.type)
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }
}

extension StatePanel {
    /// The words for each fault, in one place, so every screen explains trouble the same way.
    init(fault: ShopFault, about subject: String, retry: @escaping () -> Void) {
        let (title, message) = switch fault {
        case .offline: ("No connection", "We could not load \(subject). Nothing has been lost.")
        case .storage: ("Could not open", "This phone could not read \(subject). Nothing has been deleted.")
        case .soldOut(let names): ("Sold out", "\(names.formatted()) sold out before the order was placed. You have not been charged.")
        case .paymentDeclined: ("Payment declined", "Nothing was charged.")
        case .emptyBag: ("Your bag is empty", "Add something first.")
        }
        self.init(mood: fault == .emptyBag ? .empty : .dulled, title: title, message: message, actionTitle: "Try again", action: retry)
    }
}

#Preview("Empty") { StatePanel(mood: .empty, title: "Your bag is empty", message: "Things you add will be kept here.", actionTitle: "Go to the shop").background(.ground) }
#Preview("Offline") { StatePanel(fault: .offline, about: "your orders") {}.background(.ground) }
