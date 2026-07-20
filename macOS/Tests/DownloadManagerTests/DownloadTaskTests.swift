import XCTest
@testable import DownloadManager

final class DownloadTaskTests: XCTestCase {
    func testChunkPlanningDividesEvenly() async throws {
        let task = DownloadTask(itemID: UUID(),
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 1000,
            threadCount: 4
        )
        let chunks = await task.planChunks(totalBytes: 1000, threadCount: 4)
        XCTAssertEqual(chunks.count, 4)
        XCTAssertEqual(chunks[0].startByte, 0); XCTAssertEqual(chunks[0].endByte, 250)
        XCTAssertEqual(chunks[1].startByte, 250); XCTAssertEqual(chunks[1].endByte, 500)
        XCTAssertEqual(chunks[2].startByte, 500); XCTAssertEqual(chunks[2].endByte, 750)
        XCTAssertEqual(chunks[3].startByte, 750); XCTAssertEqual(chunks[3].endByte, 1000)
    }

    func testChunkPlanningUneven() async throws {
        let task = DownloadTask(itemID: UUID(),
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 10,
            threadCount: 3
        )
        let chunks = await task.planChunks(totalBytes: 10, threadCount: 3)
        XCTAssertEqual(chunks.count, 3)
        // 10/3 = 3 remainder 1: chunks should be [0,4), [4,7), [7,10)
        XCTAssertEqual(chunks[0].startByte, 0);  XCTAssertEqual(chunks[0].endByte, 4)
        XCTAssertEqual(chunks[1].startByte, 4);  XCTAssertEqual(chunks[1].endByte, 7)
        XCTAssertEqual(chunks[2].startByte, 7);  XCTAssertEqual(chunks[2].endByte, 10)
    }

    func testProgressAggregation() async throws {
        let task = DownloadTask(itemID: UUID(),
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 1000,
            threadCount: 4
        )
        // Simulate 3 chunks done, 1 partial
        await task.simulateProgress([250, 250, 250, 100]) // 850 total
        let progress = await task.aggregateProgress()
        XCTAssertEqual(progress, 850)
    }

    func testResumeFromExistingPartFile() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dm-chunk-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let partPath = tempDir.appendingPathComponent("file.zip.part")
        // Write partial chunk metadata
        let metadata = ChunkMetadata(chunks: [
            ChunkInfo(index: 0, startByte: 0, endByte: 500, status: .completed),
            ChunkInfo(index: 1, startByte: 500, endByte: 1000, status: .pending)
        ])
        let data = try JSONEncoder().encode(metadata)
        try data.write(to: partPath)

        let task = DownloadTask(itemID: UUID(),
            url: URL(string: "https://example.com/file.zip")!,
            savePath: tempDir.appendingPathComponent("file.zip"),
            totalBytes: 1000,
            threadCount: 2
        )
        let resumeChunks = await task.loadResumeState(from: partPath)
        XCTAssertEqual(resumeChunks?.count, 2)
        XCTAssertEqual(resumeChunks?[0].status, .completed)
        XCTAssertEqual(resumeChunks?[1].status, .pending)
    }
}
