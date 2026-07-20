import Foundation
import UserNotifications

final class NotificationService: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = NotificationService()
    private var isSetup = false
    private let setupQueue = DispatchQueue(label: "com.dm.notification-setup")

    private override init() {
        super.init()
    }

    private func ensureSetup() {
        setupQueue.sync {
            guard !isSetup else { return }
            // UNUserNotificationCenter.current() crashes without a proper .app bundle.
            // This is safe when running from a packaged .app; from swift run it's handled.
            isSetup = true
        }
    }

    func requestAuthorization() {
        ensureSetup()
        guard hasBundle() else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        UNUserNotificationCenter.current().delegate = self
    }

    func notifyDownloadComplete(filename: String) {
        guard hasBundle() else { return }
        ensureSetup()
        let content = UNMutableNotificationContent()
        content.title = "下载完成"
        content.body = "\(filename) 下载已完成"
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func notifyDownloadFailed(filename: String, error: String) {
        guard hasBundle() else { return }
        ensureSetup()
        let content = UNMutableNotificationContent()
        content.title = "下载失败"
        content.body = "\(filename): \(error)"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // Show notification while app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    private func hasBundle() -> Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }
}
