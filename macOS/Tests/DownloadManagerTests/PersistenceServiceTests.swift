import XCTest
@testable import DownloadManager

final class PersistenceServiceTests: XCTestCase {
    var sut: PersistenceService!
    var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dm-test-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        sut = PersistenceService(dataDirectory: tempDir)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    func testSaveAndLoadSettings() throws {
        let settings = AppSettings()
        settings.defaultThreadCount = 8
        settings.notifyOnComplete = false
        try sut.saveSettings(settings)
        let loaded = try sut.loadSettings()
        XCTAssertEqual(loaded.defaultThreadCount, 8)
        XCTAssertEqual(loaded.notifyOnComplete, false)
    }

    func testSaveAndLoadHistory() throws {
        let item = DownloadItem(url: URL(string: "https://example.com/file.zip")!,
                                filename: "file.zip",
                                savePath: tempDir.appendingPathComponent("file.zip"),
                                status: .completed)
        try sut.saveHistory([item])
        let loaded = try sut.loadHistory()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].filename, "file.zip")
    }

    func testLoadSettingsWhenFileMissingReturnsDefault() {
        let loaded = try? sut.loadSettings()
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.defaultThreadCount, 4)
    }

    func testSaveAndLoadPendingDownloads() throws {
        let item = DownloadItem(url: URL(string: "https://example.com/video.mp4")!,
                                filename: "video.mp4",
                                savePath: tempDir.appendingPathComponent("video.mp4"),
                                threadCount: 6)
        try sut.savePending([item])
        let loaded = try sut.loadPending()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].id, item.id)
        XCTAssertEqual(loaded[0].threadCount, 6)
    }
}
