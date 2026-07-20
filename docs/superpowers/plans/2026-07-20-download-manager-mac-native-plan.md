# macOS Native Download Manager — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS download manager (SwiftUI, macOS 14+) with multi-threaded HTTP downloads, pause/resume, history, search, notifications, Dock progress, system tray, scheduled downloads, queue priority, and i18n (zh-CN/en-US).

**Architecture:** MVVM with Swift Concurrency + `@Observable`. DownloadManager actor orchestrates chunked downloads via URLSession Data Tasks. AppKit integration (tray/Dock/notifications) via representable protocols. JSON persistence. Xcode String Catalog for i18n.

**Tech Stack:** Swift 5.9+, SwiftUI, Swift Concurrency (async/await), URLSession, AppKit (tray/Dock/notifications), XCTest, SwiftPM

---

### File Map

All source files go under `/Users/LB/Documents/downloadTools/macOS/`. The project uses SwiftPM (Package.swift) for build.

```
macOS/
├── Package.swift
├── Sources/
│   └── DownloadManager/
│       ├── App/
│       │   ├── DownloadManagerApp.swift       # @main entry, WindowGroup
│       │   ├── AppDelegate.swift               # NSApplicationDelegate
│       │   └── ContentView.swift               # Root tab view
│       ├── UI/
│       │   ├── DownloadsView.swift             # Download list (search + sort)
│       │   ├── DownloadRowView.swift           # Single download row
│       │   ├── HistoryView.swift               # History tab
│       │   ├── AddDownloadSheet.swift          # Add download sheet
│       │   └── SettingsView.swift              # Settings sheet
│       ├── ViewModels/
│       │   ├── DownloadsViewModel.swift        # List state, search, sort
│       │   ├── HistoryViewModel.swift          # History state
│       │   └── SettingsViewModel.swift         # Settings state + persist
│       ├── Engine/
│       │   ├── DownloadManager.swift           # Central orchestrator (actor)
│       │   ├── DownloadTask.swift              # Single download (chunks + URLSession)
│       │   └── SpeedCalculator.swift           # Sliding-window speed calc
│       ├── Models/
│       │   ├── DownloadItem.swift              # @Observable download model
│       │   └── AppSettings.swift              # @Observable settings model
│       ├── Services/
│       │   ├── PersistenceService.swift        # JSON read/write
│       │   ├── NotificationService.swift       # UNUserNotificationCenter
│       │   ├── DockProgressService.swift       # NSDockTile
│       │   ├── TrayService.swift               # NSStatusBar
│       │   └── ScheduleService.swift          # Timer + schedule.json
│       └── Resources/
│           └── Localizable.xcstrings           # String Catalog
└── Tests/
    └── DownloadManagerTests/
        ├── SpeedCalculatorTests.swift
        ├── DownloadManagerTests.swift
        ├── DownloadTaskTests.swift
        └── PersistenceServiceTests.swift
```

---

### Task 1: Project Scaffold

**Files:**
- Create: `macOS/Package.swift`

- [ ] **Step 1: Create Package.swift**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DownloadManager",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "DownloadManager",
            path: "Sources/DownloadManager",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "DownloadManagerTests",
            dependencies: ["DownloadManager"],
            path: "Tests/DownloadManagerTests"
        )
    ]
)
```

- [ ] **Step 2: Create directory structure**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS
mkdir -p Sources/DownloadManager/App Sources/DownloadManager/UI \
         Sources/DownloadManager/ViewModels Sources/DownloadManager/Engine \
         Sources/DownloadManager/Models Sources/DownloadManager/Services \
         Sources/DownloadManager/Resources Tests/DownloadManagerTests
touch Sources/DownloadManager/Resources/.gitkeep
```

- [ ] **Step 3: Verify scaffold compiles**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS
swift build 2>&1 | head -5
```
Expected output: "warning: no targets to build" or similar (no source files yet, that's fine).

---

### Task 2: Data Models

**Files:**
- Create: `macOS/Sources/DownloadManager/Models/DownloadItem.swift`
- Create: `macOS/Sources/DownloadManager/Models/AppSettings.swift`

- [ ] **Step 1: Create DownloadItem.swift**

```swift
import Foundation

enum DownloadStatus: String, Codable, Sendable {
    case pending, downloading, paused, completed, failed, canceled, scheduled
}

@Observable
final class DownloadItem: Identifiable, Codable {
    let id: UUID
    var url: URL
    var filename: String
    var savePath: URL
    var totalBytes: Int64
    var downloadedBytes: Int64
    var speed: Double
    var status: DownloadStatus
    var threadCount: Int
    var startTime: Date?
    var endTime: Date?
    var errorMessage: String?
    var scheduleTime: Date?
    var priority: Int

    enum CodingKeys: String, CodingKey {
        case id, url, filename, savePath, totalBytes, downloadedBytes, speed,
             status, threadCount, startTime, endTime, errorMessage, scheduleTime, priority
    }

    init(
        url: URL, filename: String, savePath: URL,
        totalBytes: Int64 = 0, downloadedBytes: Int64 = 0,
        speed: Double = 0, status: DownloadStatus = .pending,
        threadCount: Int = 4, scheduleTime: Date? = nil, priority: Int = 0
    ) {
        self.id = UUID()
        self.url = url
        self.filename = filename
        self.savePath = savePath
        self.totalBytes = totalBytes
        self.downloadedBytes = downloadedBytes
        self.speed = speed
        self.status = status
        self.threadCount = threadCount
        self.scheduleTime = scheduleTime
        self.priority = priority
    }
}
```

- [ ] **Step 2: Create AppSettings.swift**

```swift
import Foundation

enum Language: String, Codable, Sendable {
    case zhCN = "zh-CN"
    case enUS = "en-US"
}

@Observable
final class AppSettings: Codable {
    var defaultThreadCount: Int = 4
    var defaultSavePath: URL
    var language: Language = .zhCN
    var notifyOnComplete: Bool = true

    enum CodingKeys: String, CodingKey {
        case defaultThreadCount, defaultSavePath, language, notifyOnComplete
    }

    init() {
        self.defaultSavePath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads")
    }

    // Manual Codable conformance for URL
    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultThreadCount = try container.decodeIfPresent(Int.self, forKey: .defaultThreadCount) ?? 4
        let path = try container.decodeIfPresent(String.self, forKey: .defaultSavePath) ?? ""
        defaultSavePath = URL(fileURLWithPath: path.isEmpty ? 
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path : path)
        language = try container.decodeIfPresent(Language.self, forKey: .language) ?? .zhCN
        notifyOnComplete = try container.decodeIfPresent(Bool.self, forKey: .notifyOnComplete) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(defaultThreadCount, forKey: .defaultThreadCount)
        try container.encode(defaultSavePath.path, forKey: .defaultSavePath)
        try container.encode(language, forKey: .language)
        try container.encode(notifyOnComplete, forKey: .notifyOnComplete)
    }
}
```

- [ ] **Step 3: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build
```
Expected: Build succeeds.

---

### Task 3: SpeedCalculator

**Files:**
- Create: `macOS/Sources/DownloadManager/Engine/SpeedCalculator.swift`
- Create: `macOS/Tests/DownloadManagerTests/SpeedCalculatorTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import DownloadManager

final class SpeedCalculatorTests: XCTestCase {
    func testSpeedUpdatesWithinWindow() {
        let calc = SpeedCalculator(windowSeconds: 3)
        calc.addSample(bytes: 1_000_000, at: Date(timeIntervalSince1970: 1000))
        calc.addSample(bytes: 2_000_000, at: Date(timeIntervalSince1970: 1001))
        calc.addSample(bytes: 3_000_000, at: Date(timeIntervalSince1970: 1002))
        // 2MB over 2s = 1MB/s
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1002))
        XCTAssertEqual(speed, 1_000_000, accuracy: 1_000)
    }

    func testSpeedDropsOldSamples() {
        let calc = SpeedCalculator(windowSeconds: 2)
        calc.addSample(bytes: 1_000_000, at: Date(timeIntervalSince1970: 1000))
        calc.addSample(bytes: 2_000_000, at: Date(timeIntervalSince1970: 1003))
        // Only most recent sample: 1MB over 0s = 0 (single point has no delta)
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1003))
        XCTAssertEqual(speed, 1_000_000, accuracy: 1_000)
    }

    func testZeroSamples() {
        let calc = SpeedCalculator(windowSeconds: 3)
        XCTAssertEqual(calc.averageSpeed(at: Date()), 0)
    }

    func testSingleSample() {
        let calc = SpeedCalculator(windowSeconds: 3)
        calc.addSample(bytes: 500_000, at: Date(timeIntervalSince1970: 1000))
        let speed = calc.averageSpeed(at: Date(timeIntervalSince1970: 1000))
        XCTAssertEqual(speed, 0) // no time delta with single point
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter SpeedCalculatorTests 2>&1
```
Expected: FAIL (no such module)

- [ ] **Step 3: Write minimal implementation**

```swift
import Foundation

final class SpeedCalculator: @unchecked Sendable {
    private let windowSeconds: TimeInterval
    private var samples: [(bytes: Int64, time: Date)] = []

    init(windowSeconds: TimeInterval = 3) {
        self.windowSeconds = windowSeconds
    }

    func addSample(bytes: Int64, at time: Date = Date()) {
        samples.append((bytes, time))
        let cutoff = time.addingTimeInterval(-windowSeconds)
        samples.removeAll { $0.time < cutoff }
    }

    func averageSpeed(at time: Date = Date()) -> Double {
        let cutoff = time.addingTimeInterval(-windowSeconds)
        let recent = samples.filter { $0.time >= cutoff }
        guard recent.count >= 2 else {
            // Return latest bytes if only one sample (instantaneous)
            return recent.last.map { Double($0.bytes) } ?? 0
        }
        guard let first = recent.first, let last = recent.last else { return 0 }
        let deltaBytes = Double(last.bytes - first.bytes)
        let deltaTime = last.time.timeIntervalSince(first.time)
        guard deltaTime > 0 else { return 0 }
        return deltaBytes / deltaTime
    }

    func reset() {
        samples.removeAll()
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter SpeedCalculatorTests 2>&1
```
Expected: ALL 4 tests PASS

---

### Task 4: PersistenceService

**Files:**
- Create: `macOS/Sources/DownloadManager/Services/PersistenceService.swift`
- Create: `macOS/Tests/DownloadManagerTests/PersistenceServiceTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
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
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter PersistenceServiceTests 2>&1
```
Expected: FAIL (no such type)

- [ ] **Step 3: Write implementation**

```swift
import Foundation

final class PersistenceService: Sendable {
    private let dataDirectory: URL
    private let decoder = JSONDecoder()
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    init(dataDirectory: URL) {
        self.dataDirectory = dataDirectory
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Settings
    func saveSettings(_ settings: AppSettings) throws {
        let url = dataDirectory.appendingPathComponent("settings.json")
        try encoder.encode(settings).write(to: url)
    }

    func loadSettings() throws -> AppSettings {
        let url = dataDirectory.appendingPathComponent("settings.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return AppSettings() }
        let data = try Data(contentsOf: url)
        return try decoder.decode(AppSettings.self, from: data)
    }

    // MARK: - History
    func saveHistory(_ items: [DownloadItem]) throws {
        let url = dataDirectory.appendingPathComponent("history.json")
        try encoder.encode(items).write(to: url)
    }

    func loadHistory() throws -> [DownloadItem] {
        let url = dataDirectory.appendingPathComponent("history.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try decoder.decode([DownloadItem].self, from: data)
    }

    // MARK: - Pending downloads (crash recovery)
    func savePending(_ items: [DownloadItem]) throws {
        let url = dataDirectory.appendingPathComponent("pending-downloads.json")
        try encoder.encode(items).write(to: url)
    }

    func loadPending() throws -> [DownloadItem] {
        let url = dataDirectory.appendingPathComponent("pending-downloads.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try decoder.decode([DownloadItem].self, from: data)
    }

    // MARK: - Schedules
    func saveSchedules(_ items: [DownloadItem]) throws {
        let url = dataDirectory.appendingPathComponent("schedules.json")
        try encoder.encode(items).write(to: url)
    }

    func loadSchedules() throws -> [DownloadItem] {
        let url = dataDirectory.appendingPathComponent("schedules.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let data = try Data(contentsOf: url)
        return try decoder.decode([DownloadItem].self, from: data)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter PersistenceServiceTests 2>&1
```
Expected: ALL tests PASS

---

### Task 5: DownloadTask (Engine)

**Files:**
- Create: `macOS/Sources/DownloadManager/Engine/DownloadTask.swift`
- Create: `macOS/Tests/DownloadManagerTests/DownloadTaskTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import DownloadManager

final class DownloadTaskTests: XCTestCase {
    func testChunkPlanningDividesEvenly() throws {
        let task = DownloadTask(
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 1000,
            threadCount: 4
        )
        let chunks = task.planChunks(totalBytes: 1000, threadCount: 4)
        XCTAssertEqual(chunks.count, 4)
        XCTAssertEqual(chunks[0].startByte, 0); XCTAssertEqual(chunks[0].endByte, 250)
        XCTAssertEqual(chunks[1].startByte, 250); XCTAssertEqual(chunks[1].endByte, 500)
        XCTAssertEqual(chunks[2].startByte, 500); XCTAssertEqual(chunks[2].endByte, 750)
        XCTAssertEqual(chunks[3].startByte, 750); XCTAssertEqual(chunks[3].endByte, 1000)
    }

    func testChunkPlanningUneven() throws {
        let task = DownloadTask(
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 10,
            threadCount: 3
        )
        let chunks = task.planChunks(totalBytes: 10, threadCount: 3)
        XCTAssertEqual(chunks.count, 3)
        // 10/3 = 3 remainder 1: chunks should be [0,4), [4,7), [7,10)
        XCTAssertEqual(chunks[0].startByte, 0);  XCTAssertEqual(chunks[0].endByte, 4)
        XCTAssertEqual(chunks[1].startByte, 4);  XCTAssertEqual(chunks[1].endByte, 7)
        XCTAssertEqual(chunks[2].startByte, 7);  XCTAssertEqual(chunks[2].endByte, 10)
    }

    func testProgressAggregation() throws {
        let task = DownloadTask(
            url: URL(string: "https://example.com/file.zip")!,
            savePath: URL(fileURLWithPath: "/tmp/file.zip"),
            totalBytes: 1000,
            threadCount: 4
        )
        // Simulate 3 chunks done, 1 partial
        task.chunkProgress = [250, 250, 250, 100] // 850 total
        let progress = task.aggregateProgress()
        XCTAssertEqual(progress, 850)
    }

    func testResumeFromExistingPartFile() throws {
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

        let task = DownloadTask(
            url: URL(string: "https://example.com/file.zip")!,
            savePath: tempDir.appendingPathComponent("file.zip"),
            totalBytes: 1000,
            threadCount: 2
        )
        let resumeChunks = task.loadResumeState(from: partPath)
        XCTAssertEqual(resumeChunks?.count, 2)
        XCTAssertEqual(resumeChunks?[0].status, .completed)
        XCTAssertEqual(resumeChunks?[1].status, .pending)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter DownloadTaskTests 2>&1
```
Expected: FAIL (no such type)

- [ ] **Step 3: Write the implementation**

```swift
import Foundation

// MARK: - Chunk Types
struct ChunkInfo: Codable, Equatable, Sendable {
    let index: Int
    let startByte: Int64
    let endByte: Int64
    var status: ChunkStatus = .pending
}

enum ChunkStatus: String, Codable, Sendable {
    case pending, active, completed, failed
}

struct ChunkMetadata: Codable, Sendable {
    let chunks: [ChunkInfo]
}

actor DownloadTask {
    let id: UUID
    let url: URL
    let savePath: URL
    let totalBytes: Int64
    let threadCount: Int
    private(set) var chunkProgress: [Int64] = []
    private(set) var chunks: [ChunkInfo] = []
    private var urlSession: URLSession?
    private var isCancelled = false

    init(url: URL, savePath: URL, totalBytes: Int64, threadCount: Int) {
        self.id = UUID()
        self.url = url
        self.savePath = savePath
        self.totalBytes = totalBytes
        self.threadCount = max(1, min(threadCount, 32))
    }

    // MARK: - Chunk Planning
    func planChunks(totalBytes: Int64, threadCount: Int) -> [ChunkInfo] {
        guard totalBytes > 0, threadCount > 0 else { return [] }
        let baseSize = totalBytes / Int64(threadCount)
        let remainder = totalBytes % Int64(threadCount)
        var chunks: [ChunkInfo] = []
        var offset: Int64 = 0
        for i in 0..<threadCount {
            let size = baseSize + (Int64(i) < remainder ? 1 : 0)
            chunks.append(ChunkInfo(index: i, startByte: offset, endByte: offset + size))
            offset += size
        }
        self.chunks = chunks
        self.chunkProgress = chunks.map { _ in 0 }
        return chunks
    }

    // MARK: - Progress
    func aggregateProgress() -> Int64 {
        chunkProgress.reduce(0, +)
    }

    // MARK: - Resume support
    func loadResumeState(from partFile: URL) -> [ChunkInfo]? {
        guard let data = try? Data(contentsOf: partFile) else { return nil }
        guard let metadata = try? JSONDecoder().decode(ChunkMetadata.self, from: data) else { return nil }
        self.chunks = metadata.chunks
        self.chunkProgress = metadata.chunks.map { $0.status == .completed ? ($0.endByte - $0.startByte) : 0 }
        return metadata.chunks
    }

    func cancel() {
        isCancelled = true
        urlSession?.invalidateAndCancel()
    }

    var cancelled: Bool { isCancelled }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter DownloadTaskTests 2>&1
```
Expected: ALL tests PASS

---

### Task 6: DownloadManager (Actor Orchestrator)

**Files:**
- Create: `macOS/Sources/DownloadManager/Engine/DownloadManager.swift`
- Create: `macOS/Tests/DownloadManagerTests/DownloadManagerTests.swift`

The DownloadManager actor is the central coordinator. It owns the active download map, manages state transitions, coordinates chunk downloads, recovers state on launch, and pushes state updates via a callback closure (to avoid tight coupling with SwiftUI observation inside an actor).

- [ ] **Step 1: Write the failing test**

```swift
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
        XCTAssertEqual(item.status, .pending)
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
        guard let cancelled = await sut.item(for: item.id) else {
            return XCTFail("Item should exist")
        }
        XCTAssertEqual(cancelled.status, .canceled)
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
        // Persist a pending item, then create a new manager — should recover it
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
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter DownloadManagerActorTests 2>&1
```
Expected: FAIL

- [ ] **Step 3: Write the implementation**

```swift
import Foundation

actor DownloadManager {
    private var activeDownloads: [UUID: DownloadItem] = [:]
    private(set) var history: [DownloadItem] = []
    private var tasks: [UUID: DownloadTask] = [:]
    private let persistence: PersistenceService
    private var speedCalculator = SpeedCalculator()

    // Callback to push state updates to the main actor for SwiftUI observation
    var onStateChange: (() -> Void)?

    var activeItems: [DownloadItem] {
        Array(activeDownloads.values)
    }

    init(persistence: PersistenceService) {
        self.persistence = persistence
        // Recover pending downloads from crash
        if let pending = try? persistence.loadPending() {
            for var item in pending {
                item.status = .pending
                activeDownloads[item.id] = item
            }
        }
        // Load history
        if let savedHistory = try? persistence.loadHistory() {
            self.history = savedHistory
        }
    }

    // MARK: - CRUD
    func addDownload(
        url: URL, filename: String, savePath: URL,
        threadCount: Int = 4, scheduleTime: Date? = nil, priority: Int = 0
    ) -> DownloadItem {
        let item = DownloadItem(
            url: url, filename: filename, savePath: savePath,
            threadCount: threadCount, scheduleTime: scheduleTime, priority: priority
        )
        if scheduleTime != nil {
            item.status = .scheduled
        }
        activeDownloads[item.id] = item
        persistPending()
        notifyStateChange()
        return item
    }

    func item(for id: UUID) -> DownloadItem? {
        activeDownloads[id]
    }

    func pauseDownload(id: UUID) {
        guard let item = activeDownloads[id], item.status == .downloading else { return }
        tasks[id]?.cancel()
        tasks[id] = nil
        item.status = .paused
        persistPending()
        notifyStateChange()
    }

    func resumeDownload(id: UUID) {
        guard let item = activeDownloads[id], item.status == .paused else { return }
        item.status = .downloading
        // Actual download start delegated to startDownload method
        persistPending()
        notifyStateChange()
    }

    func cancelDownload(id: UUID) {
        guard let item = activeDownloads[id] else { return }
        tasks[id]?.cancel()
        tasks[id] = nil
        item.status = .canceled
        moveToHistory(item)
        activeDownloads.removeValue(forKey: id)
        persistPending()
        notifyStateChange()
    }

    func deleteDownload(id: UUID) {
        guard let item = activeDownloads[id] else { return }
        tasks[id]?.cancel()
        tasks[id] = nil
        item.endTime = Date()
        moveToHistory(item)
        activeDownloads.removeValue(forKey: id)
        persistPending()
        notifyStateChange()
    }

    func removeHistory(id: UUID) {
        history.removeAll { $0.id == id }
        try? persistence.saveHistory(history)
        notifyStateChange()
    }

    func clearHistory() {
        history.removeAll()
        try? persistence.saveHistory([])
        notifyStateChange()
    }

    // MARK: - Query
    func sortedItems(by sortField: SortField = .priority) -> [DownloadItem] {
        let items = activeDownloads.values.sorted { a, b in
            switch sortField {
            case .priority: a.priority > b.priority
            case .addedDate: (a.startTime ?? .distantPast) > (b.startTime ?? .distantPast)
            case .filename: a.filename.localizedCaseInsensitiveCompare(b.filename) == .orderedAscending
            case .status: a.status.rawValue < b.status.rawValue
            }
        }
        return items
    }

    func searchResults(query: String) -> [DownloadItem] {
        guard !query.isEmpty else { return Array(activeDownloads.values) }
        return activeDownloads.values.filter {
            $0.filename.localizedCaseInsensitiveContains(query)
        }
    }

    // MARK: - Scheduling
    func getScheduledDownloads() -> [DownloadItem] {
        activeDownloads.values.filter { $0.status == .scheduled }
    }

    func updateSchedule(id: UUID, newTime: Date) {
        guard let item = activeDownloads[id] else { return }
        item.scheduleTime = newTime
        persistPending()
        notifyStateChange()
    }

    // MARK: - Internal
    func moveToHistory(_ item: DownloadItem) {
        history.append(item)
        try? persistence.saveHistory(history)
    }

    private func persistPending() {
        let pending = activeDownloads.values.filter { $0.status != .canceled }
        try? persistence.savePending(Array(pending))
        let schedules = pending.filter { $0.status == .scheduled }
        try? persistence.saveSchedules(Array(schedules))
    }

    nonisolated func notifyStateChange() {
        Task { @MainActor in
            self.onStateChange?()
        }
    }
}

enum SortField: String, CaseIterable {
    case priority, addedDate, filename, status
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter DownloadManagerActorTests 2>&1
```
Expected: ALL tests PASS

---

### Task 7: DownloadsViewModel

**Files:**
- Create: `macOS/Sources/DownloadManager/ViewModels/DownloadsViewModel.swift`

- [ ] **Step 1: Create DownloadsViewModel.swift**

```swift
import Foundation
import Observation

@Observable
final class DownloadsViewModel {
    var searchText: String = ""
    var sortField: SortField = .priority
    var errorMessage: String?

    private let downloadManager: DownloadManager
    private(set) var items: [DownloadItem] = []

    var filteredItems: [DownloadItem] {
        let filtered = searchText.isEmpty ? items : items.filter {
            $0.filename.localizedCaseInsensitiveContains(searchText)
        }
        return filtered.sorted { a, b in
            switch sortField {
            case .priority: a.priority > b.priority
            case .addedDate: (a.startTime ?? .distantPast) > (b.startTime ?? .distantPast)
            case .filename: a.filename.localizedCaseInsensitiveCompare(b.filename) == .orderedAscending
            case .status: a.status.rawValue < b.status.rawValue
            }
        }
    }

    init(downloadManager: DownloadManager) {
        self.downloadManager = downloadManager
        // Register for state updates
        downloadManager.onStateChange = { [weak self] in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        refresh()
    }

    func refresh() {
        Task {
            let items = await downloadManager.activeItems
            await MainActor.run {
                self.items = items
            }
        }
    }

    // MARK: - Actions
    func startDownload(url: URL, filename: String, savePath: URL, threads: Int, schedule: Date?) {
        guard let savePathURL = URL(string: savePath.path) ?? savePath as? URL else { return }
        Task {
            let _ = await downloadManager.addDownload(
                url: url, filename: filename, savePath: savePath,
                threadCount: threads, scheduleTime: schedule
            )
            refresh()
        }
    }

    func pause(id: UUID) {
        Task { await downloadManager.pauseDownload(id: id); refresh() }
    }

    func resume(id: UUID) {
        Task { await downloadManager.resumeDownload(id: id); refresh() }
    }

    func cancel(id: UUID) {
        Task { await downloadManager.cancelDownload(id: id); refresh() }
    }

    func delete(id: UUID) {
        Task { await downloadManager.deleteDownload(id: id); refresh() }
    }
}
```

- [ ] **Step 2: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 8: HistoryViewModel + SettingsViewModel

**Files:**
- Create: `macOS/Sources/DownloadManager/ViewModels/HistoryViewModel.swift`
- Create: `macOS/Sources/DownloadManager/ViewModels/SettingsViewModel.swift`

- [ ] **Step 1: Create HistoryViewModel.swift**

```swift
import Foundation
import Observation

@Observable
final class HistoryViewModel {
    private(set) var items: [DownloadItem] = []

    private let downloadManager: DownloadManager

    init(downloadManager: DownloadManager) {
        self.downloadManager = downloadManager
        downloadManager.onStateChange = { [weak self] in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
        refresh()
    }

    func refresh() {
        Task {
            let history = await downloadManager.history
            await MainActor.run {
                self.items = history.sorted { ($0.endTime ?? .distantPast) > ($1.endTime ?? .distantPast) }
            }
        }
    }

    func remove(id: UUID) {
        Task { await downloadManager.removeHistory(id: id); refresh() }
    }

    func clearAll() {
        Task { await downloadManager.clearHistory(); refresh() }
    }
}
```

- [ ] **Step 2: Create SettingsViewModel.swift**

```swift
import Foundation
import Observation

@Observable
final class SettingsViewModel {
    var defaultThreadCount: Int {
        didSet { save() }
    }
    var defaultSavePath: URL {
        didSet { save() }
    }
    var language: Language {
        didSet { save() }
    }
    var notifyOnComplete: Bool {
        didSet { save() }
    }

    private let persistence: PersistenceService

    var settings: AppSettings {
        let s = AppSettings()
        s.defaultThreadCount = defaultThreadCount
        s.defaultSavePath = defaultSavePath
        s.language = language
        s.notifyOnComplete = notifyOnComplete
        return s
    }

    init(persistence: PersistenceService) {
        self.persistence = persistence
        let loaded = (try? persistence.loadSettings()) ?? AppSettings()
        self.defaultThreadCount = loaded.defaultThreadCount
        self.defaultSavePath = loaded.defaultSavePath
        self.language = loaded.language
        self.notifyOnComplete = loaded.notifyOnComplete
    }

    func save() {
        let s = AppSettings()
        s.defaultThreadCount = defaultThreadCount
        s.defaultSavePath = defaultSavePath
        s.language = language
        s.notifyOnComplete = notifyOnComplete
        try? persistence.saveSettings(s)
    }
}
```

- [ ] **Step 3: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 9: ContentView + DownloadsView + DownloadRowView

**Files:**
- Create: `macOS/Sources/DownloadManager/App/ContentView.swift`
- Create: `macOS/Sources/DownloadManager/UI/DownloadsView.swift`
- Create: `macOS/Sources/DownloadManager/UI/DownloadRowView.swift`

- [ ] **Step 1: Create ContentView.swift**

```swift
import SwiftUI

struct ContentView: View {
    @State private var selectedTab: Tab = .downloads
    @State private var showAddSheet = false
    @State private var showSettings = false
    @Environment(DownloadsViewModel.self) private var downloadsVM
    @Environment(HistoryViewModel.self) private var historyVM
    @Environment(SettingsViewModel.self) private var settingsVM
    @Environment(\.locale) private var locale

    enum Tab: String, CaseIterable {
        case downloads, history
    }

    var body: some View {
        VStack(spacing: 0) {
            // Tab bar
            HStack(spacing: 0) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    Button(action: { selectedTab = tab }) {
                        Text(tabLabel(tab))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(selectedTab == tab ? Color.accentColor.opacity(0.15) : .clear)
                            .foregroundColor(selectedTab == tab ? .accentColor : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .overlay(alignment: .bottom) {
                Divider()
            }

            // Content
            switch selectedTab {
            case .downloads:
                DownloadsView()
            case .history:
                HistoryView()
            }
        }
        .frame(minWidth: 700, minHeight: 500)
        .sheet(isPresented: $showAddSheet) {
            AddDownloadSheet()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    private func tabLabel(_ tab: Tab) -> String {
        let key = tab == .downloads ? "tab.downloads" : "tab.history"
        return localizedString(key)
    }

    private func localizedString(_ key: String) -> String {
        // Simple i18n lookup based on current locale
        let isZH = locale.identifier.lowercased().hasPrefix("zh")
        switch key {
        case "tab.downloads": return isZH ? "下载列表" : "Downloads"
        case "tab.history": return isZH ? "历史记录" : "History"
        default: return key
        }
    }
}
```

- [ ] **Step 2: Create DownloadsView.swift**

```swift
import SwiftUI

struct DownloadsView: View {
    @Environment(DownloadsViewModel.self) private var viewModel
    @State private var showAddSheet = false

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                TextField("搜索下载...", text: Bindable(viewModel).searchText)
                    .textFieldStyle(.plain)
                if !viewModel.searchText.isEmpty {
                    Button(action: { viewModel.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                // Sort picker
                Picker("排序", selection: Bindable(viewModel).sortField) {
                    Text("优先级").tag(SortField.priority)
                    Text("日期").tag(SortField.addedDate)
                    Text("文件名").tag(SortField.filename)
                    Text("状态").tag(SortField.status)
                }
                .pickerStyle(.menu)
                .frame(width: 120)
            }
            .padding(8)
            .background(Color(.controlBackgroundColor))

            Divider()

            // Download list
            let items = viewModel.filteredItems
            if items.isEmpty {
                Spacer()
                VStack(spacing: 16) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("暂无下载任务")
                        .font(.title3)
                        .foregroundColor(.secondary)
                    Text("点击 + 添加下载链接")
                        .foregroundColor(.secondary.opacity(0.7))
                    Button("添加下载") {
                        showAddSheet = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            DownloadRowView(item: item)
                            Divider()
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddDownloadSheet()
        }
        .toolbar {
            ToolbarItemGroup {
                Button(action: { showAddSheet = true }) {
                    Label("添加下载", systemImage: "plus")
                }
                Button(action: { /* paste from clipboard */ }) {
                    Label("粘贴 URL", systemImage: "clipboard")
                }
            }
        }
    }
}
```

- [ ] **Step 3: Create DownloadRowView.swift**

```swift
import SwiftUI

struct DownloadRowView: View {
    let item: DownloadItem
    @Environment(DownloadsViewModel.self) private var viewModel
    @State private var showDetails = false

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                // File icon
                Image(systemName: "doc")
                    .foregroundColor(colorForStatus(item.status))
                    .frame(width: 24)

                // Filename + URL
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.filename)
                        .lineLimit(1)
                        .fontWeight(.medium)
                    if showDetails {
                        Text(item.url.absoluteString)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Speed / Status
                if item.status == .downloading {
                    Text(formatSpeed(item.speed))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
                Text(statusLabel(item.status))
                    .font(.caption)
                    .foregroundColor(colorForStatus(item.status))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(colorForStatus(item.status).opacity(0.12))
                    .cornerRadius(4)
            }

            // Progress bar
            if item.totalBytes > 0 {
                ProgressView(value: Double(item.downloadedBytes) / Double(item.totalBytes))
                    .tint(colorForStatus(item.status))
                HStack {
                    Text("\(formatBytes(item.downloadedBytes)) / \(formatBytes(item.totalBytes))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Spacer()
                    if item.totalBytes > 0 {
                        Text(String(format: "%.1f%%", Double(item.downloadedBytes) / Double(item.totalBytes) * 100))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }
                }
            }

            // Actions
            HStack {
                Button(action: { showDetails.toggle() }) {
                    Image(systemName: showDetails ? "chevron.up" : "chevron.down")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)

                Spacer()

                switch item.status {
                case .downloading:
                    actionButton("pause.fill", .orange) { viewModel.pause(id: item.id) }
                    actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                case .paused:
                    actionButton("play.fill", .green) { viewModel.resume(id: item.id) }
                    actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                case .completed, .failed, .canceled:
                    actionButton("trash", .secondary) { viewModel.delete(id: item.id) }
                case .scheduled:
                    actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                default:
                    EmptyView()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func actionButton(_ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundColor(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.1))
                .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }

    private func colorForStatus(_ status: DownloadStatus) -> Color {
        switch status {
        case .downloading: return .blue
        case .paused: return .orange
        case .completed: return .green
        case .failed: return .red
        case .canceled: return .gray
        case .scheduled: return .purple
        case .pending: return .secondary
        }
    }

    private func statusLabel(_ status: DownloadStatus) -> String {
        switch status {
        case .downloading: return "下载中"
        case .paused: return "已暂停"
        case .completed: return "已完成"
        case .failed: return "错误"
        case .canceled: return "已取消"
        case .scheduled: return "定时"
        case .pending: return "等待中"
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func formatSpeed(_ speed: Double) -> String {
        if speed <= 0 { return "--/s" }
        return formatBytes(Int64(speed)) + "/s"
    }
}
```

- [ ] **Step 4: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 10: HistoryView + AddDownloadSheet + SettingsView

**Files:**
- Create: `macOS/Sources/DownloadManager/UI/HistoryView.swift`
- Create: `macOS/Sources/DownloadManager/UI/AddDownloadSheet.swift`
- Create: `macOS/Sources/DownloadManager/UI/SettingsView.swift`

- [ ] **Step 1: Create HistoryView.swift**

```swift
import SwiftUI

struct HistoryView: View {
    @Environment(HistoryViewModel.self) private var viewModel

    var body: some View {
        if viewModel.items.isEmpty {
            VStack(spacing: 16) {
                Image(systemName: "clock")
                    .font(.system(size: 48))
                    .foregroundColor(.secondary.opacity(0.5))
                Text("暂无历史记录")
                    .font(.title3)
                    .foregroundColor(.secondary)
                Text("完成的下载将显示在这里")
                    .foregroundColor(.secondary.opacity(0.7))
            }
        } else {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(role: .destructive, action: { viewModel.clearAll() }) {
                        Label("清空历史", systemImage: "trash")
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.red)
                    .padding(.trailing, 12)
                }
                .padding(.vertical, 4)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.items) { item in
                            HistoryRowView(item: item)
                            Divider()
                        }
                    }
                }
            }
        }
    }
}

private struct HistoryRowView: View {
    let item: DownloadItem
    @Environment(HistoryViewModel.self) private var viewModel

    var body: some View {
        HStack {
            Image(systemName: iconForStatus(item.status))
                .foregroundColor(colorForStatus(item.status))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.filename)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(formatBytes(item.totalBytes))
                        .font(.caption)
                    if let start = item.startTime, let end = item.endTime {
                        Text(formatDuration(end.timeIntervalSince(start)))
                            .font(.caption)
                    }
                    Text(formattedDate(item.endTime ?? item.startTime ?? Date()))
                        .font(.caption)
                }
                .foregroundColor(.secondary)
            }
            Spacer()
            statusBadge(item.status)
            Button(action: { viewModel.remove(id: item.id) }) {
                Image(systemName: "trash")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func iconForStatus(_ status: DownloadStatus) -> String {
        switch status {
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.circle.fill"
        case .canceled: return "xmark.circle.fill"
        default: return "questionmark.circle"
        }
    }

    private func colorForStatus(_ status: DownloadStatus) -> Color {
        switch status {
        case .completed: return .green
        case .failed: return .red
        case .canceled: return .gray
        default: return .secondary
        }
    }

    private func statusBadge(_ status: DownloadStatus) -> some View {
        let text: String = {
            switch status {
            case .completed: return "已完成"
            case .failed: return "错误"
            case .canceled: return "已取消"
            default: return status.rawValue
            }
        }()
        return Text(text)
            .font(.caption2)
            .foregroundColor(colorForStatus(status))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(colorForStatus(status).opacity(0.12))
            .cornerRadius(4)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let totalSec = Int(interval)
        if totalSec < 60 { return "\(totalSec)s" }
        let min = totalSec / 60
        let sec = totalSec % 60
        if min < 60 { return "\(min)m \(sec)s" }
        let hr = min / 60
        return "\(hr)h \(min % 60)m"
    }

    private func formattedDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f.string(from: date)
    }
}
```

- [ ] **Step 2: Create AddDownloadSheet.swift**

```swift
import SwiftUI

struct AddDownloadSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DownloadsViewModel.self) private var downloadsVM
    @Environment(SettingsViewModel.self) private var settingsVM

    @State private var urlString = ""
    @State private var savePath: URL
    @State private var threads: Double
    @State private var scheduleDate: Date = Date().addingTimeInterval(3600)
    @State private var enableSchedule = false
    @State private var errorMessage: String?

    init() {
        let settings = (try? PersistenceService(dataDirectory: 
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!)
            .loadSettings()) ?? AppSettings()
        _savePath = State(initialValue: settings.defaultSavePath)
        _threads = State(initialValue: Double(settings.defaultThreadCount))
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("添加下载")
                .font(.title2)
                .fontWeight(.semibold)

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .font(.caption)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("URL").font(.caption).foregroundColor(.secondary)
                TextField("https://example.com/file.zip", text: $urlString)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("保存路径").font(.caption).foregroundColor(.secondary)
                HStack {
                    TextField("保存路径", text: .init(
                        get: { savePath.path },
                        set: { if let url = URL(string: $0) { savePath = url } }
                    ))
                    .textFieldStyle(.roundedBorder)
                    Button("浏览") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.begin { response in
                            if response == .OK, let url = panel.url {
                                savePath = url
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("线程数 (\(Int(threads)))").font(.caption).foregroundColor(.secondary)
                Slider(value: $threads, in: 1...32, step: 1)
                HStack {
                    Text("1").font(.caption2).foregroundColor(.secondary)
                    Spacer()
                    Text("32").font(.caption2).foregroundColor(.secondary)
                }
            }

            Toggle("定时下载", isOn: $enableSchedule)
            if enableSchedule {
                DatePicker("开始时间", selection: $scheduleDate, in: Date()...)
            }

            HStack {
                Button("取消") { dismiss() }
                    .buttonStyle(.bordered)
                Button("开始下载") { startDownload() }
                    .buttonStyle(.borderedProminent)
                    .disabled(urlString.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func startDownload() {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespaces)) else {
            errorMessage = "无效的 URL"
            return
        }
        let filename = url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent
        downloadsVM.startDownload(
            url: url,
            filename: filename,
            savePath: savePath,
            threads: Int(threads),
            schedule: enableSchedule ? scheduleDate : nil
        )
        dismiss()
    }
}
```

- [ ] **Step 3: Create SettingsView.swift**

```swift
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SettingsViewModel.self) private var viewModel

    var body: some View {
        VStack(spacing: 16) {
            Text("设置")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 4) {
                Text("默认保存路径").font(.caption).foregroundColor(.secondary)
                HStack {
                    TextField("路径", text: .init(
                        get: { viewModel.defaultSavePath.path },
                        set: { if let url = URL(string: $0) { viewModel.defaultSavePath = url } }
                    ))
                    .textFieldStyle(.roundedBorder)
                    Button("浏览") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        panel.begin { response in
                            if response == .OK, let url = panel.url {
                                viewModel.defaultSavePath = url
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("默认线程数 (\(viewModel.defaultThreadCount))").font(.caption).foregroundColor(.secondary)
                Slider(value: .init(
                    get: { Double(viewModel.defaultThreadCount) },
                    set: { viewModel.defaultThreadCount = Int($0) }
                ), in: 1...32, step: 1)
            }

            Picker("语言 / Language", selection: .init(
                get: { viewModel.language },
                set: { viewModel.language = $0 }
            )) {
                Text("中文").tag(Language.zhCN)
                Text("English").tag(Language.enUS)
            }

            Toggle("下载完成时通知", isOn: .init(
                get: { viewModel.notifyOnComplete },
                set: { viewModel.notifyOnComplete = $0 }
            ))

            HStack {
                Button("关闭") { dismiss() }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
```

- [ ] **Step 4: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 11: NotificationService

**Files:**
- Create: `macOS/Sources/DownloadManager/Services/NotificationService.swift`

- [ ] **Step 1: Create NotificationService.swift**

```swift
import Foundation
import UserNotifications

final class NotificationService: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = NotificationService()

    private override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func notifyDownloadComplete(filename: String) {
        let content = UNMutableNotificationContent()
        content.title = "下载完成"
        content.body = "\(filename) 下载已完成"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func notifyDownloadFailed(filename: String, error: String) {
        let content = UNMutableNotificationContent()
        content.title = "下载失败"
        content.body = "\(filename): \(error)"
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    // Show notification while app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
```

- [ ] **Step 2: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 12: DockProgressService

**Files:**
- Create: `macOS/Sources/DownloadManager/Services/DockProgressService.swift`

- [ ] **Step 1: Create DockProgressService.swift**

```swift
import AppKit

final class DockProgressService {
    static let shared = DockProgressService()
    private var progressView: ProgressDockTileView?

    private init() {}

    func updateProgress(completed: Int64, total: Int64) {
        guard total > 0 else {
            NSApp.dockTile.badgeLabel = nil
            return
        }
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
    var progress: Double = 0 {
        didSet { needsDisplay = true }
    }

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
```

- [ ] **Step 2: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 13: TrayService

**Files:**
- Create: `macOS/Sources/DownloadManager/Services/TrayService.swift`

- [ ] **Step 1: Create TrayService.swift**

```swift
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
        let icon = activeCount > 0 ? "⬇️" : "⬇"
        button.title = activeCount > 0 ? "\(icon) \(activeCount)" : icon

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }

    @objc private func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first?.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
```

- [ ] **Step 2: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds

---

### Task 14: ScheduleService

**Files:**
- Create: `macOS/Sources/DownloadManager/Services/ScheduleService.swift`

- [ ] **Step 1: Write the failing test**

```swift
import XCTest
@testable import DownloadManager

final class ScheduleServiceTests: XCTestCase {
    func testCheckDueDownloadsReturnsPendingItems() async {
        let now = Date()
        let dueItem = DownloadItem(
            url: URL(string: "https://example.com/a.zip")!,
            filename: "a.zip",
            savePath: URL(fileURLWithPath: "/tmp/a.zip"),
            status: .scheduled,
            scheduleTime: now.addingTimeInterval(-10) // 10s ago — due
        )
        let futureItem = DownloadItem(
            url: URL(string: "https://example.com/b.zip")!,
            filename: "b.zip",
            savePath: URL(fileURLWithPath: "/tmp/b.zip"),
            status: .scheduled,
            scheduleTime: now.addingTimeInterval(3600) // 1h later — not due
        )
        let due = ScheduleService.checkDue(items: [dueItem, futureItem], now: now)
        XCTAssertEqual(due.count, 1)
        XCTAssertEqual(due[0].id, dueItem.id)
    }

    func testNoDueItemsReturnsEmpty() {
        let now = Date()
        let futureItem = DownloadItem(
            url: URL(string: "https://example.com/c.zip")!,
            filename: "c.zip",
            savePath: URL(fileURLWithPath: "/tmp/c.zip"),
            status: .scheduled,
            scheduleTime: now.addingTimeInterval(3600)
        )
        let due = ScheduleService.checkDue(items: [futureItem], now: now)
        XCTAssertTrue(due.isEmpty)
    }

    func testOnlyScheduledItemsAreChecked() {
        let now = Date()
        let downloading = DownloadItem(
            url: URL(string: "https://example.com/d.zip")!,
            filename: "d.zip",
            savePath: URL(fileURLWithPath: "/tmp/d.zip"),
            status: .downloading,
            scheduleTime: now.addingTimeInterval(-10)
        )
        let due = ScheduleService.checkDue(items: [downloading], now: now)
        XCTAssertTrue(due.isEmpty) // not .scheduled status
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter ScheduleServiceTests 2>&1
```
Expected: FAIL

- [ ] **Step 3: Write the implementation**

```swift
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
            self?.checkNow()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func checkNow() {
        // Called externally — the DownloadManager provides the scheduled items
    }

    static func checkDue(items: [DownloadItem], now: Date = Date()) -> [DownloadItem] {
        items.filter { item in
            guard item.status == .scheduled, let scheduleTime = item.scheduleTime else { return false }
            return scheduleTime <= now
        }
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test --filter ScheduleServiceTests 2>&1
```
Expected: ALL tests PASS

---

### Task 15: App Entry Point + AppDelegate

**Files:**
- Create: `macOS/Sources/DownloadManager/App/DownloadManagerApp.swift`
- Create: `macOS/Sources/DownloadManager/App/AppDelegate.swift`

- [ ] **Step 1: Create AppDelegate.swift**

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Setup tray
        TrayService.shared.setup()
        // Request notification permission
        NotificationService.shared.requestAuthorization()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Persist pending downloads handled by DownloadManager on state change
    }
}
```

- [ ] **Step 2: Create DownloadManagerApp.swift**

```swift
import SwiftUI

@main
struct DownloadManagerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    let persistence: PersistenceService
    let downloadManager: DownloadManager
    let downloadsViewModel: DownloadsViewModel
    let historyViewModel: HistoryViewModel
    let settingsViewModel: SettingsViewModel

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("com.dm.app")
        let persistence = PersistenceService(dataDirectory: appSupport)
        let downloadManager = DownloadManager(persistence: persistence)

        self.persistence = persistence
        self.downloadManager = downloadManager
        self.downloadsViewModel = DownloadsViewModel(downloadManager: downloadManager)
        self.historyViewModel = HistoryViewModel(downloadManager: downloadManager)
        self.settingsViewModel = SettingsViewModel(persistence: persistence)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(downloadsViewModel)
                .environment(historyViewModel)
                .environment(settingsViewModel)
                .frame(minWidth: 700, minHeight: 500)
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
    }
}
```

- [ ] **Step 3: Verify full app compiles**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds — all target compiles

- [ ] **Step 4: Verify all tests pass**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift test 2>&1
```
Expected: ALL tests PASS

---

### Task 16: i18n Resources

**Files:**
- Create: `macOS/Sources/DownloadManager/Resources/Localizable.xcstrings`

- [ ] **Step 1: Create Localizable.xcstrings**

An .xcstrings file is a JSON-based String Catalog. Create the file:

```json
{
  "sourceLanguage" : "en",
  "strings" : {
    "tab.downloads" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Downloads" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "下载列表" } }
      }
    },
    "tab.history" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "History" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "历史记录" } }
      }
    },
    "download.add" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Add Download" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "添加下载" } }
      }
    },
    "download.empty" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "No downloads yet" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "暂无下载任务" } }
      }
    },
    "download.status.downloading" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Downloading" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "下载中" } }
      }
    },
    "download.status.paused" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Paused" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "已暂停" } }
      }
    },
    "download.status.completed" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Completed" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "已完成" } }
      }
    },
    "download.status.failed" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Error" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "错误" } }
      }
    },
    "download.status.canceled" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Canceled" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "已取消" } }
      }
    },
    "download.status.scheduled" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Scheduled" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "定时" } }
      }
    },
    "download.search.placeholder" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Search downloads..." } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "搜索下载..." } }
      }
    },
    "dialog.add.title" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Add Download" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "添加下载" } }
      }
    },
    "dialog.add.url.label" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "URL" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "URL" } }
      }
    },
    "dialog.add.savePath.label" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Save Path" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "保存路径" } }
      }
    },
    "dialog.add.threads.label" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Threads" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "线程数" } }
      }
    },
    "dialog.add.start" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Start Download" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "开始下载" } }
      }
    },
    "dialog.settings.title" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Settings" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "设置" } }
      }
    },
    "history.empty" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "No history yet" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "暂无历史记录" } }
      }
    },
    "notification.complete.title" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Download Complete" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "下载完成" } }
      }
    },
    "notification.failed.title" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Download Failed" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "下载失败" } }
      }
    },
    "settings.savePath" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Default Save Path" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "默认保存路径" } }
      }
    },
    "settings.threads" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Default Threads" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "默认线程数" } }
      }
    },
    "settings.language" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Language" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "语言" } }
      }
    },
    "settings.notifications" : {
      "localizations" : {
        "en" : { "stringUnit" : { "state" : "translated", "value" : "Notify on completion" } },
        "zh" : { "stringUnit" : { "state" : "translated", "value" : "下载完成时通知" } }
      }
    }
  },
  "version" : "1.0"
}
```

- [ ] **Step 2: Verify compile**

Run:
```bash
cd /Users/LB/Documents/downloadTools/macOS && swift build 2>&1
```
Expected: Build succeeds with resources processed

---

### Spec Coverage Check

| Spec Requirement | Implementation Task |
|---|---|
| Data models (DownloadItem, AppSettings, enums) | Task 2 |
| Multi-threaded chunked download engine | Task 5 |
| Pause/Resume/Cancel/Delete/Retry | Task 6 |
| SpeedCalculator (sliding window) | Task 3 |
| DownloadManager state orchestration | Task 6 |
| Persistence (settings/history/pending/schedules) | Task 4 |
| Crash recovery (pending-downloads.json) | Task 6 (init) |
| DownloadsViewModel (search, sort, priority) | Task 7 |
| HistoryViewModel | Task 8 |
| SettingsViewModel | Task 8 |
| ContentView (tab bar) | Task 9 |
| DownloadsView (search bar, sort picker, list) | Task 9 |
| DownloadRowView (progress, actions, status) | Task 9 |
| HistoryView | Task 10 |
| AddDownloadSheet (URL, path, threads, schedule) | Task 10 |
| SettingsView (path, threads, language, notify) | Task 10 |
| NotificationService (UNUserNotificationCenter) | Task 11 |
| DockProgressService (badge + progress bar) | Task 12 |
| TrayService (NSStatusBar, menu) | Task 13 |
| ScheduleService (Timer + due check) | Task 14 |
| App entry + AppDelegate | Task 15 |
| i18n (Localizable.xcstrings zh-CN + en-US) | Task 16 |
| All tests pass | Task 15 (Step 4) |

---

## Execution

Plan complete and saved to `docs/superpowers/plans/2026-07-20-download-manager-mac-native-plan.md`.

**Two execution options:**

1. **Subagent-Driven (recommended)** — I dispatch a fresh subagent per task, review between tasks, fast iteration

2. **Inline Execution** — Execute tasks in this session using executing-plans, batch execution with checkpoints

**Which approach?**
