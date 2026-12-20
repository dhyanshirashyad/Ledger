// Adapted 2026-12-17 from Iron/NotificationManager.swift.
// Copyright © 2019 Karim Abou Zeid Software. GPLv3.
import Foundation
import UserNotifications

enum RestAlerts {
    static let key = "Ledger.restComplete"

    static func schedule(_ end: Date?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [key])
        center.removeDeliveredNotifications(withIdentifiers: [key])
        guard let end, end.timeIntervalSinceNow > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Rest complete"
        content.sound = .default
        let timer = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: key, content: content, trigger: timer), withCompletionHandler: nil)
    }

    static func request(_ completion: @escaping @MainActor (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound]) { allowed, _ in
            DispatchQueue.main.async { completion(allowed) }
        }
    }
}
