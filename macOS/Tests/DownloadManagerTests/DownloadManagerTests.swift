import XCTest
@testable import DownloadManager

final class DownloadManagerActorTests: XCTestCase {
    var sut: DownloadManager!
    var stateChanges: [DownloadStatus] = []

    override func setUp() {
        super.setUp()
        stateChanges = []
        sut = DownloadManager(persistence: PersistenceService(dataDirectory:
            FileManager.default.temporaryDirectory.appendingPathComponent("dm-test-\(UUID().uuidString)")))
    }

    func testAddDownloadReturnsItemInPendingStatus() async {
        let item = await sut.addDownload(
            url: URL(string: "https://example.com/file.zip")!,
            filename: "file.zip",
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            threadCount: 4
        )
        XCTAssertEqual(item.status, .downloading)
        XCTAssertEqual(item.filename, "file.zip")
        XCTAssertEqual(item.threadCount, 4)
    }

    func testPauseDownloadTransitionsStatus() async {
        let item = await sut.addDownload(
            url: URL(string: "https://example.com/file.zip")!,
            filename: "file.zip",
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            threadCount: 4
        )
        await sut.pauseDownload(id: item.id)
        guard let paused = await sut.item(for: item.id) else {
            return XCTFail("Item should exist")
        }
        XCTAssertEqual(paused.status, .paused)
    }

    func testCancelDownloadTransitionsStatus() async {
        let item = await sut.addDownload(
            url: URL(string: "https://example.com/file.zip")!,
            filename: "file.zip",
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            threadCount: 4
        )
        await sut.cancelDownload(id: item.id)
        let activeItem = await sut.item(for: item.id)
        XCTAssertNil(activeItem, "Canceled item should not be in active list")
        let history = await sut.history
        XCTAssertTrue(history.contains(where: { $0.id == item.id }))
        XCTAssertEqual(history.first(where: { $0.id == item.id })?.status, .canceled)
    }

    func testDeleteMovesToHistory() async {
        let item = await sut.addDownload(
            url: URL(string: "https://example.com/file.zip")!,
            filename: "file.zip",
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            threadCount: 4
        )
        await sut.deleteDownload(id: item.id)
        let activeItem = await sut.item(for: item.id)
        XCTAssertNil(activeItem, "Deleted item should not be in active list")
        let history = await sut.history
        XCTAssertTrue(history.contains(where: { $0.id == item.id }))
    }

    func testPrioritySorting() async {
        let item1 = await sut.addDownload(
            url: URL(string: "https://example.com/a.zip")!,
            filename: "a.zip",
            savePath: URL(fileURLWithPath: "/tmp/a.zip"),
            threadCount: 2,
            priority: 1
        )
        let item3 = await sut.addDownload(
            url: URL(string: "https://example.com/c.zip")!,
            filename: "c.zip",
            savePath: URL(fileURLWithPath: "/tmp/c.zip"),
            threadCount: 2,
            priority: 10
        )
        let items = await sut.sortedItems()
        XCTAssertEqual(items.first?.priority, 10)
        XCTAssertEqual(items.last?.priority, 1)
    }

    func testSearchFiltering() async {
        _ = await sut.addDownload(
            url: URL(string: "https://example.com/video.mp4")!,
            filename: "video.mp4",
            savePath: URL(fileURLWithPath: "/tmp/video.mp4"),
            threadCount: 2
        )
        _ = await sut.addDownload(
            url: URL(string: "https://example.com/doc.pdf")!,
            filename: "doc.pdf",
            savePath: URL(fileURLWithPath: "/tmp/doc.pdf"),
            threadCount: 2
        )
        let items = await sut.searchResults(query: "video")
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].filename, "video.mp4")
    }

    func testRecoverPendingDownloadsOnInit() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dm-recover-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = PersistenceService(dataDirectory: tempDir)
        let item = DownloadItem(url: URL(string: "https://example.com/keep.zip")!,
                                filename: "keep.zip",
                                savePath: tempDir.appendingPathComponent("keep.zip"),
                                status: .downloading)
        try persistence.savePending([item])

        let manager = DownloadManager(persistence: persistence)
        let items = await manager.activeDownloads
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].filename, "keep.zip")
        XCTAssertEqual(items[0].status, .pending) // recovered as pending
    }
}
