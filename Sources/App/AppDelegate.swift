import UIKit
import UserNotifications

/// Branche les notifications locales sur l'application : catégories d'actions,
/// présentation au premier plan et gestion des liens profonds.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        NotificationService.registerCategories()
        return true
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        AppRouter.shared.handle(url: url)
        return true
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        if let route = userInfo[WeeklyReportNotification.routeKey] as? String,
            route == WeeklyReportNotification.route
        {
            await MainActor.run {
                AppRouter.shared.showWeeklyReport()
            }
            return
        }
        guard let raw = userInfo["habitID"] as? String,
            let habitID = UUID(uuidString: raw)
        else { return }

        await NotificationActionHandler.handle(
            actionIdentifier: response.actionIdentifier,
            habitID: habitID
        )
    }
}
