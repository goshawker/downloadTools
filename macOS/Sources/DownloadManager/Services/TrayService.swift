import AppKit

final class TrayService {
    static let shared = TrayService()
    private var statusItem: NSStatusItem?
    private var activeCount: Int = 0

    private init() {}

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: 22)
        updateIcon()
    }

    func updateBadge(count: Int) {
        activeCount = count
        updateIcon()
    }

    private func updateIcon() {
        guard let button = statusItem?.button else { return }

        // Load 22x22 logo from app bundle Resources
        if let imagePath = Bundle.main.path(forResource: "logo", ofType: "png"),
           let image = NSImage(contentsOfFile: imagePath) {
            image.isTemplate = false
            button.image = image
        } else {
            button.title = "↓"
            button.font = NSFont.systemFont(ofSize: 12)
        }

        let menu = NSMenu()
        if activeCount > 0 {
            let item = NSMenuItem(title: "下载中 (\(activeCount))", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            menu.addItem(NSMenuItem.separator())
        }
        menu.addItem(NSMenuItem(title: "显示窗口", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }

    @objc private func showWindow() { NSApp.activate(ignoringOtherApps: true); NSApp.windows.first?.makeKeyAndOrderFront(nil) }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
