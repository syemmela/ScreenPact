import UIKit
import BackgroundTasks
import FirebaseCore
import FirebaseAuth
import FirebaseMessaging

final class AppDelegate: NSObject, UIApplicationDelegate {
    static let syncTaskIdentifier = "com.prakrittech.screenpact.sync"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FirebaseApp.configure()
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in
            DispatchQueue.main.async {
                application.registerForRemoteNotifications()
            }
        }

        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.syncTaskIdentifier, using: nil) { task in
            Self.handleBackgroundSync(task: task as! BGAppRefreshTask)
        }
        Self.scheduleBackgroundSync()

        Messaging.messaging().delegate = self

        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Messaging.messaging().apnsToken = deviceToken
    }

    static func scheduleBackgroundSync() {
        let request = BGAppRefreshTaskRequest(identifier: syncTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handleBackgroundSync(task: BGAppRefreshTask) {
        scheduleBackgroundSync()
        guard let uid = Auth.auth().currentUser?.uid else {
            task.setTaskCompleted(success: true)
            return
        }
        let syncTask = Task {
            await SyncService.shared.syncNow(uid: uid)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { syncTask.cancel() }
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, let uid = Auth.auth().currentUser?.uid else { return }
        Task { try? await FirestoreService.shared.registerFCMToken(uid: uid, token: fcmToken) }
    }
}
