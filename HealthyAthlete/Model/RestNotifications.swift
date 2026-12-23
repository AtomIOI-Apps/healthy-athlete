import Foundation
import UserNotifications

/// "Rest's up" local notification, so you can lock the phone between sets.
/// One pending notification at a time; logging a new set replaces it.
enum RestNotifications {
    private static let id = "rest-timer"

    static var isDisabled: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func requestPermission() {
        guard !isDisabled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func schedule(at date: Date, body: String) {
        guard !isDisabled else { return }
        cancel()
        let seconds = date.timeIntervalSinceNow
        guard seconds > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest's up"
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
