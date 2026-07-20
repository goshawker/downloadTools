import Foundation

enum DownloadStatus: String, Codable, Sendable {
    case pending, downloading, paused, completed, failed, canceled, scheduled
}

struct DownloadItem: Identifiable, Codable, Sendable {
    var id: UUID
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
