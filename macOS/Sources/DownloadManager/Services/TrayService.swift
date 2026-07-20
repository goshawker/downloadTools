import AppKit

final class TrayService {
    static let shared = TrayService()
    private var statusItem: NSStatusItem?
    private var activeCount: Int = 0

    private init() {}

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateMenu()
    }

    func updateBadge(count: Int) {
        activeCount = count
        updateMenu()
    }

    private func updateMenu() {
        guard let button = statusItem?.button else { return }
        button.title = activeCount > 0 ? "⬇ \(activeCount)" : "⬇"
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }

    @objc private func showWindow() { NSApp.activate(ignoringOtherApps: true); NSApp.windows.first?.makeKeyAndOrderFront(nil) }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
