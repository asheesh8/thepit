import UIKit
import UserNotifications

/// What the iPhone tells the app outside any screen: where it can be reached, and which notification was tapped.
@MainActor final class PhoneDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var pit: Pit?
    /// Tapped before the app had opened.
    private var waiting: [AnyHashable: Any]?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func attach(_ pit: Pit) {
        self.pit = pit
        if let waiting {
            open(waiting)
            self.waiting = nil
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        pit?.alerts.address(.alert, token)
    }
    /// Always the case on a free Apple account.
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        pit?.alerts.address(.alert, nil)
    }

    /// Nothing drops down over the app while it's being used.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.list] }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let room = info["room"] as? String
        let page = info["page"] as? String
        await MainActor.run { open(["room": room as Any, "page": page as Any]) }
    }

    private func open(_ info: [AnyHashable: Any]) {
        guard let pit else {
            waiting = info
            return
        }
        if info["page"] as? String == "close", let day = pit.unclosed { pit.page = .close(day) }
        if let room = (info["room"] as? String).flatMap(UUID.init) { pit.openRoom(room) }
    }
}
