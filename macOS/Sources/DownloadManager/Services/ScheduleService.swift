import Foundation

final class ScheduleService {
    private var timer: Timer?
    private let onDueDownload: (DownloadItem) -> Void

    init(onDueDownload: @escaping (DownloadItem) -> Void) {
        self.onDueDownload = onDueDownload
    }

    func startChecking(every interval: TimeInterval = 60) {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            // Check is triggered externally via checkNow
        }
    }

    func stop() { timer?.invalidate(); timer = nil }

    func checkNow(items: [DownloadItem]) {
        let due = ScheduleService.checkDue(items: items)
        for item in due {
            onDueDownload(item)
        }
    }

    static func checkDue(items: [DownloadItem], now: Date = Date()) -> [DownloadItem] {
        items.filter { item in
            guard item.status == .scheduled, let scheduleTime = item.scheduleTime else { return false }
            return scheduleTime <= now
        }
    }
}
