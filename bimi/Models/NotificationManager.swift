//
//  NotificationsManager.swift
//  bimi
//
//  Created by Alvi Moreno on 11/12/2025.
//

import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    // MARK: - Permission

    func requestAuthorizationIfNeeded(completion: ((Bool) -> Void)? = nil) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                // First time: ask
                UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                    DispatchQueue.main.async {
                        completion?(granted)
                    }
                }
            case .denied:
                DispatchQueue.main.async {
                    completion?(false)
                }
            case .authorized, .provisional, .ephemeral:
                DispatchQueue.main.async {
                    completion?(true)
                }
            @unknown default:
                DispatchQueue.main.async {
                    completion?(false)
                }
            }
        }
    }

    // MARK: - Scheduling

    func scheduleDailyMealReminders(
        breakfastHour: Int = 9,
        dinnerHour: Int = 19
    ) {
        // Clear old ones with our identifiers
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            "meal_reminder_breakfast",
            "meal_reminder_dinner"
        ])

        // Create 2 notifications: morning + evening
        scheduleDailyReminder(
            identifier: "meal_reminder_breakfast",
            title: "Log your breakfast 🍳",
            body: "Snap your first meal of the day in Bimi.",
            hour: breakfastHour,
            minute: 0
        )

        scheduleDailyReminder(
            identifier: "meal_reminder_dinner",
            title: "Log your dinner 🍽️",
            body: "Don’t forget to capture what you’re eating tonight.",
            hour: dinnerHour,
            minute: 0
        )
    }

    private func scheduleDailyReminder(
        identifier: String,
        title: String,
        body: String,
        hour: Int,
        minute: Int
    ) {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute

        let trigger = UNCalendarNotificationTrigger(
            dateMatching: components,
            repeats: true
        )

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling notification \(identifier): \(error)")
            }
        }
    }

    func cancelMealReminders() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [
                "meal_reminder_breakfast",
                "meal_reminder_dinner"
            ])
    }

    // MARK: - Foreground behavior

    // Show banner even when app is open
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
