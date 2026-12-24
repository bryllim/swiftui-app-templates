import SwiftUI
import UIKit

extension View {
    /// Runs when the system is short of memory. SwiftUI has no word for it.
    func onMemoryWarning(perform: @escaping () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in perform() }
    }
}
