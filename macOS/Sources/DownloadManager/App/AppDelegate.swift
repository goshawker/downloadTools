import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        TrayService.shared.setup()
        NotificationService.shared.requestAuthorization()
    }
}
