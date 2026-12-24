import Foundation
import UserNotifications

/// Tells someone who has left the app that a session is over.
protocol Reminder: Sendable {
    /// Asks the system for permission. Called only when the person turns the setting on.
    func ask() async -> Bool
    /// Replaces whatever was waiting to be said.
    func say(_ title: String, _ body: String, at moment: Date, withSound: Bool) async
    func cancel() async
}

struct SystemReminder: Reminder {
    private static let id = "ending"

    func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func say(_ title: String, _ body: String, at moment: Date, withSound: Bool) async {
        let wait = moment.timeIntervalSinceNow
        guard wait > 1 else { return await cancel() }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = withSound ? UNNotificationSound(named: UNNotificationSoundName(Chime.file)) : nil
        // Adding one with the same identifier replaces the last. If the system refuses it there is nothing to
        // be done about it here: the session itself is still timed and kept.
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(
            identifier: Self.id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
    }

    func cancel() async {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.id])
    }
}

/// Says nothing and is always allowed to. For previews, staged launches and tests.
struct SilentReminder: Reminder {
    var isAllowed = true

    func ask() async -> Bool { isAllowed }
    func say(_ title: String, _ body: String, at moment: Date, withSound: Bool) async {}
    func cancel() async {}
}
