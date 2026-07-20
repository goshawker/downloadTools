import AppKit

final class DockProgressService {
    static let shared = DockProgressService()
    private var progressView: ProgressDockTileView?

    private init() {}

    func updateProgress(completed: Int64, total: Int64) {
        guard total > 0 else { NSApp.dockTile.badgeLabel = nil; return }
        let fraction = Double(completed) / Double(total)
        let percentage = Int(fraction * 100)
        NSApp.dockTile.badgeLabel = "\(percentage)%"
        if progressView == nil {
            progressView = ProgressDockTileView()
            NSApp.dockTile.contentView = progressView
        }
        progressView?.progress = fraction
        NSApp.dockTile.display()
    }

    func clearProgress() {
        NSApp.dockTile.badgeLabel = nil
        progressView = nil
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
    }
}

private class ProgressDockTileView: NSView {
    var progress: Double = 0 { didSet { needsDisplay = true } }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard progress > 0 else { return }
        let barRect = NSRect(x: 2, y: 2, width: bounds.width - 4, height: 8)
        let bgPath = NSBezierPath(roundedRect: barRect, xRadius: 3, yRadius: 3)
        NSColor.darkGray.withAlphaComponent(0.3).setFill()
        bgPath.fill()
        let fillRect = NSRect(x: 2, y: 2, width: (bounds.width - 4) * progress, height: 8)
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 3, yRadius: 3)
        NSColor.systemBlue.setFill()
        fillPath.fill()
    }
}
