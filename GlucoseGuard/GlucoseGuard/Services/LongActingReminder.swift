import Foundation
import UserNotifications

/// An optional daily reminder to log the long-acting dose. Wording stays neutral.
enum LongActingReminder {
    private static let identifier = "longacting.daily"

    /// Returns false if the user did not allow notifications.
    static func enable(hour: Int, minute: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }

        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = "糖心"
        content.body = "要記錄今天的長效胰島素嗎？"
        var time = DateComponents()
        time.hour = hour
        time.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        return true
    }

    static func disable() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// The cycle long-acting plan's two one-off notifications per cycle: the day the increase starts
/// and the day it goes back to the baseline. Nothing else is sent.
enum CyclePlanReminder {
    private static let increaseID = "cycleplan.increase"
    private static let backID = "cycleplan.back"

    /// Uses the long-acting reminder time when set, otherwise 07:30.
    static func schedule(increase: Date, back: Date, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        cancel()
        let minutes = UserDefaults.standard.object(forKey: "longacting.reminder.minutes") as? Int ?? 7 * 60 + 30
        await add(id: increaseID, on: increase, minutes: minutes, now: now,
                  body: "週期長效計畫：今天起依計畫小幅增加長效，請先確認昨晚沒有低血糖。")
        await add(id: backID, on: back, minutes: minutes, now: now,
                  body: "週期長效計畫：今天起回到基準劑量。")
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [increaseID, backID])
    }

    private static func add(id: String, on day: Date, minutes: Int, now: Date, body: String) async {
        let calendar = Calendar.current
        guard let fire = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
              fire > now else { return }
        let content = UNMutableNotificationContent()
        content.title = "糖心"
        content.body = body
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content,
                                                                                trigger: trigger))
    }
}
