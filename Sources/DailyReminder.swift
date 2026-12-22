import Foundation
import UserNotifications

/// One repeating local notification. The chosen time stays on the phone.
enum DailyReminder {
    static let id = "aybread.daily"
    static let key = "aybread.reminder.minutes"
    static let choices = [8 * 60, 12 * 60 + 30, 18 * 60, 21 * 60]

    static func label(_ minutes: Int) -> String {
        let date = Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func components(_ minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60)
    }

    static func allowed() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func set(_ minutes: Int?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard let minutes else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time to read"
        content.body = "Ten Armenian cards take a few minutes."
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components(minutes), repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}
