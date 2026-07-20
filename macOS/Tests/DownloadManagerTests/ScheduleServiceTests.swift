import XCTest
@testable import DownloadManager

final class ScheduleServiceTests: XCTestCase {
    func testCheckDueDownloadsReturnsPendingItems() {
        let now = Date()
        let dueItem = DownloadItem(url: URL(string: "https://example.com/a.zip")!, filename: "a.zip", savePath: URL(fileURLWithPath: "/tmp/a.zip"), status: .scheduled, scheduleTime: now.addingTimeInterval(-10))
        let futureItem = DownloadItem(url: URL(string: "https://example.com/b.zip")!, filename: "b.zip", savePath: URL(fileURLWithPath: "/tmp/b.zip"), status: .scheduled, scheduleTime: now.addingTimeInterval(3600))
        let due = ScheduleService.checkDue(items: [dueItem, futureItem], now: now)
        XCTAssertEqual(due.count, 1)
        XCTAssertEqual(due[0].id, dueItem.id)
    }

    func testNoDueItemsReturnsEmpty() {
        let now = Date()
        let futureItem = DownloadItem(url: URL(string: "https://example.com/c.zip")!, filename: "c.zip", savePath: URL(fileURLWithPath: "/tmp/c.zip"), status: .scheduled, scheduleTime: now.addingTimeInterval(3600))
        let due = ScheduleService.checkDue(items: [futureItem], now: now)
        XCTAssertTrue(due.isEmpty)
    }

    func testOnlyScheduledItemsAreChecked() {
        let now = Date()
        let downloading = DownloadItem(url: URL(string: "https://example.com/d.zip")!, filename: "d.zip", savePath: URL(fileURLWithPath: "/tmp/d.zip"), status: .downloading, scheduleTime: now.addingTimeInterval(-10))
        let due = ScheduleService.checkDue(items: [downloading], now: now)
        XCTAssertTrue(due.isEmpty)
    }
}
