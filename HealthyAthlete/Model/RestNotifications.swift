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

    static func schedule(after seconds: Int, exerciseName: String) {
        guard !isDisabled else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard seconds > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest's up"
        content.body = "Next set: \(exerciseName)"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
