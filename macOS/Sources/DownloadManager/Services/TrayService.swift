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

        if activeCount > 0 {
            button.image = trayIcon(with: "\(activeCount)")
        } else {
            button.image = trayIcon(with: nil)
        }
        button.image?.isTemplate = true

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }

    private func trayIcon(with badge: String?) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        image.lockFocus()

        // Draw a downward arrow
        let path = NSBezierPath()
        let midX = size.width / 2
        let arrowTop: CGFloat = 4
        let arrowBottom: CGFloat = 14
        let arrowHalf: CGFloat = 5

        // Arrow shaft
        path.move(to: NSPoint(x: midX, y: arrowTop))
        path.line(to: NSPoint(x: midX, y: arrowBottom))

        // Arrow head
        path.move(to: NSPoint(x: midX - arrowHalf, y: arrowBottom - arrowHalf))
        path.line(to: NSPoint(x: midX, y: arrowBottom))
        path.line(to: NSPoint(x: midX + arrowHalf, y: arrowBottom - arrowHalf))

        NSColor.black.setStroke()
        path.lineWidth = 2
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()

        image.unlockFocus()

        // If badge count, overlay a small badge
        if let badge = badge, !badge.isEmpty {
            let badgeImage = NSImage(size: size)
            badgeImage.lockFocus()
            image.draw(at: .zero, from: .zero, operation: .copy, fraction: 1.0)

            let badgeSize: CGFloat = 14
            let badgeRect = NSRect(x: size.width - badgeSize, y: size.height - badgeSize, width: badgeSize, height: badgeSize)
            let circle = NSBezierPath(ovalIn: badgeRect)
            NSColor.systemRed.setFill()
            circle.fill()

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.boldSystemFont(ofSize: 9),
                .foregroundColor: NSColor.white
            ]
            let str = NSAttributedString(string: badge, attributes: attrs)
            let strSize = str.size()
            let strRect = NSRect(
                x: badgeRect.midX - strSize.width / 2,
                y: badgeRect.midY - strSize.height / 2,
                width: strSize.width,
                height: strSize.height
            )
            str.draw(in: strRect)

            badgeImage.unlockFocus()
            return badgeImage
        }

        return image
    }

    @objc private func showWindow() { NSApp.activate(ignoringOtherApps: true); NSApp.windows.first?.makeKeyAndOrderFront(nil) }
    @objc private func quitApp() { NSApp.terminate(nil) }
}
