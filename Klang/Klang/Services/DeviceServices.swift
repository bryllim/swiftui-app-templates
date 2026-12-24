import UIKit
import UserNotifications

/// Keeps the screen on while there is a bar to look at.
@MainActor
protocol ScreenAwake: AnyObject {
    func keepAwake(_ awake: Bool)
}

final class SystemScreenAwake: ScreenAwake {
    func keepAwake(_ awake: Bool) { UIApplication.shared.isIdleTimerDisabled = awake }
}

/// Tells the lifter rest is over when the app is not on screen. In the app, the screen and haptics do that job.
@MainActor
protocol RestAlerts: AnyObject {
    func requestPermission() async -> Bool
    func schedule(at date: Date, message: String)
    func cancel()
}

final class LocalRestAlerts: RestAlerts {
    private let identifier = "rest-over"

    func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func schedule(at date: Date, message: String) {
        let seconds = date.timeIntervalSinceNow
        guard seconds > 1 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest is over"
        content.body = message
        content.sound = .default
        content.interruptionLevel = .active
        // Reusing the identifier replaces the previous alert, so adding 15 seconds never leaves two.
        UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: identifier, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        ))
    }

    func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// Stand-ins for previews and tests. They remember what they were asked.
final class QuietDevice: ScreenAwake, RestAlerts {
    private(set) var isAwake = false
    private(set) var scheduledFor: Date?
    var grantsPermission = true

    func keepAwake(_ awake: Bool) { isAwake = awake }
    func requestPermission() async -> Bool { grantsPermission }
    func schedule(at date: Date, message: String) { scheduledFor = date }
    func cancel() { scheduledFor = nil }
}
