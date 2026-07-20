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
