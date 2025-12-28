//
//  NotificationManager.swift
//  ogrenme
//
//  Created by Ozan Aktaş on 19.09.2025.
//

import Foundation
import UserNotifications
import SwiftUI
import UIKit

/// Tek bildirim katmanı: bugün lokal bildirim; yarın küçük eklemeyle remote push.
final class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()
    private override init() {}

    // App ilk açıldığında çağırın.
    @MainActor
    func configureOnLaunch() {
        UNUserNotificationCenter.current().delegate = self
        requestAuthorizationIfNeeded()
    }

    @MainActor
    func requestAuthorizationIfNeeded() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, _ in
                if granted {
                    // YARIN APNs'e geçtiğimizde açılacak:
                    // self.registerForRemote()
                }
            }
        }
    }

    /// Simülatörde/lokalde event eklenince bildirim planlamak için.
    func scheduleEventNotification(title: String,
                                   body: String,
                                   triggerAfter seconds: TimeInterval = 1) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["type": "event_created"]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req)
    }

    /// Developer hesabı gelince aktif edeceğiz (simülatörde çağrılmaz).
    func registerForRemote() {
        #if !targetEnvironment(simulator)
        DispatchQueue.main.async {
            UIApplication.shared.registerForRemoteNotifications()
        }
        #endif
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension NotificationManager: UNUserNotificationCenterDelegate {
    /// Uygulama ön plandayken de banner/list/sound göster.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// Kullanıcı bildirime tıklayınca yönlendirme (Events sekmesine sinyal).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        NotificationCenter.default.post(name: .ark_goToEvents, object: nil)
        completionHandler()
    }
}

// Basit bir Notification.Name uzantısı: Events'e geçmek için sinyal.
extension Notification.Name {
    static let ark_goToEvents = Notification.Name("ark_goToEvents")
}
