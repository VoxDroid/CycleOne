//
//  NotificationService.swift
//  CycleOne
//

import OSLog
import UserNotifications

/// The part of `UNUserNotificationCenter` the app uses, so tests can stand in for it.
protocol NotificationScheduling: AnyObject {
    func requestAuthorization(options: UNAuthorizationOptions) async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removeAllPendingNotificationRequests()
}

extension UNUserNotificationCenter: NotificationScheduling {}

final class NotificationService {
    private let center: NotificationScheduling

    init(center: NotificationScheduling = UNUserNotificationCenter.current()) {
        self.center = center
    }

    /// Asks once; after that iOS answers from Settings without showing anything.
    func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            Logger.notifications.error("Permission request failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Replaces everything that was waiting with the given reminders.
    func replaceAll(with reminders: [PlannedReminder]) async {
        center.removeAllPendingNotificationRequests()
        for reminder in reminders {
            // A newer plan has replaced this one.
            if Task.isCancelled { return }
            let content = UNMutableNotificationContent()
            content.title = "CycleOne"
            content.body = reminder.body
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: reminder.dateComponents,
                repeats: reminder.day == nil
            )
            do {
                try await center.add(UNNotificationRequest(
                    identifier: reminder.id,
                    content: content,
                    trigger: trigger
                ))
            } catch {
                Logger.notifications.error("Scheduling failed: \(error.localizedDescription)")
            }
        }
    }
}
