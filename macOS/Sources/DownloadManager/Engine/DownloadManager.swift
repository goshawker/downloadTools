import Foundation
import Combine
import os.log

/// Global publisher for state change notifications (avoids actor isolation issues)
enum DownloadManagerState {
    static let publisher = PassthroughSubject<Void, Never>()
}

actor DownloadManager {
    private var downloads: [UUID: DownloadItem] = [:]
    private(set) var history: [DownloadItem] = []
    private var tasks: [UUID: DownloadTask] = [:]
    private let persistence: PersistenceService
    private var speedCalculator = SpeedCalculator()

    var activeDownloads: [DownloadItem] {
        Array(downloads.values)
    }

    init(persistence: PersistenceService) {
        self.persistence = persistence
        if let pending = try? persistence.loadPending() {
            for var item in pending {
                item.status = .pending
                downloads[item.id] = item
            }
        }
        if let savedHistory = try? persistence.loadHistory() {
            self.history = savedHistory
        }
    }

    // MARK: - CRUD
    func addDownload(
        url: URL, filename: String, savePath: URL,
        threadCount: Int = 4, scheduleTime: Date? = nil, priority: Int = 0
    ) -> DownloadItem {
        var item = DownloadItem(
            url: url, filename: filename, savePath: savePath,
            threadCount: threadCount, scheduleTime: scheduleTime, priority: priority
        )
        item.status = scheduleTime != nil ? .scheduled : .downloading
        downloads[item.id] = item
        persistPending()
        notifyStateChange()

        AppLogger.shared.log("addDownload: \(item.filename), status=\(item.status.rawValue)")
        if scheduleTime == nil {
            startDownloadEngine(for: item)
        }

        return item
    }

    private func startDownloadEngine(for item: DownloadItem) {
        speedCalculator.reset()
        let task = DownloadTask(itemID: item.id, url: item.url, savePath: item.savePath,
                                threadCount: item.threadCount)
        let taskId = item.id
        tasks[taskId] = task
        AppLogger.shared.log("startDownloadEngine: created task for \(item.url.absoluteString)")

        Task.detached(priority: .background) { [weak self] in
            guard let self = self else {
                AppLogger.shared.log("startDownloadEngine: self deallocated before task started")
                return
            }
            AppLogger.shared.log("DetachedTask: starting download engine...")

            await task.start(
                onProgress: { [weak self] id, downloaded, total in
                    guard let self = self else { return }
                    Task { await self.handleProgress(id: id, downloaded: downloaded, total: total) }
                },
                onCompletion: { [weak self] id, error in
                    AppLogger.shared.log("onCompletion called: id=\(id), result=\(error == nil ? "success" : "FAILED: \(error!.localizedDescription)")")
                    guard let self = self else { return }
                    Task { await self.handleCompletion(id: id, error: error) }
                },
                onFilename: { [weak self] filename in
                    AppLogger.shared.log("onFilename: server reports filename=\(filename)")
                    guard let self = self else { return }
                    Task { await self.handleFilename(id: taskId, filename: filename) }
                }
            )
            AppLogger.shared.log("DetachedTask: download engine finished")
        }
    }

    /// Update filename from server Content-Disposition header
    private func handleFilename(id: UUID, filename: String) {
        if var item = downloads[id] {
            item.filename = filename
            downloads[id] = item
            notifyStateChange()
        }
    }

    private func handleProgress(id: UUID, downloaded: Int64, total: Int64) {
        speedCalculator.addSample(bytes: downloaded)
        let speed = speedCalculator.averageSpeed()
        if var current = downloads[id] {
            current.downloadedBytes = downloaded
            current.totalBytes = total
            current.speed = speed
            current.status = .downloading
            downloads[id] = current
            AppLogger.shared.log("DEBUG: handleProgress speed=\(speed) downloaded=\(downloaded)/\(total)")
        } else {
            AppLogger.shared.log("DEBUG: handleProgress item not found id=\(id)")
        }
        notifyStateChange()
    }

    private func handleCompletion(id: UUID, error: Error?) {
        tasks[id] = nil
        if let error = error {
            AppLogger.shared.log("handleCompletion: FAILED - \(error.localizedDescription)")
            if var current = downloads[id] {
                current.status = .failed
                current.errorMessage = error.localizedDescription
                current.endTime = Date()
                moveToHistory(current)
                downloads.removeValue(forKey: id)
            }
        } else {
            AppLogger.shared.log("handleCompletion: SUCCESS")
            if var current = downloads[id] {
                current.status = .completed
                current.endTime = Date()
                AppLogger.shared.log("download complete: \(current.filename) -> \(current.savePath.path)")
                moveToHistory(current)
                downloads.removeValue(forKey: id)
                if !current.filename.isEmpty {
                    NotificationService.shared.notifyDownloadComplete(filename: current.filename)
                }
            }
        }
        persistPending()
        notifyStateChange()
    }

    func item(for id: UUID) -> DownloadItem? {
        downloads[id]
    }

    func pauseDownload(id: UUID) async {
        guard var item = downloads[id], item.status == .downloading else { return }
        await tasks[id]?.cancel()
        tasks[id] = nil
        item.status = .paused
        downloads[id] = item
        persistPending()
        notifyStateChange()
    }

    func resumeDownload(id: UUID) async {
        guard var item = downloads[id], item.status == .paused else { return }
        item.status = .downloading
        downloads[id] = item
        persistPending()
        notifyStateChange()
    }

    func cancelDownload(id: UUID) async {
        guard var item = downloads[id] else { return }
        await tasks[id]?.cancel()
        tasks[id] = nil
        item.status = .canceled
        moveToHistory(item)
        downloads.removeValue(forKey: id)
        persistPending()
        notifyStateChange()
    }

    func deleteDownload(id: UUID) async {
        guard var item = downloads[id] else { return }
        await tasks[id]?.cancel()
        tasks[id] = nil
        item.endTime = Date()
        moveToHistory(item)
        downloads.removeValue(forKey: id)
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
        downloads.values.sorted { a, b in
            switch sortField {
            case .priority: a.priority > b.priority
            case .addedDate: (a.startTime ?? .distantPast) > (b.startTime ?? .distantPast)
            case .filename: a.filename.localizedCaseInsensitiveCompare(b.filename) == .orderedAscending
            case .status: a.status.rawValue < b.status.rawValue
            }
        }
    }

    func searchResults(query: String) -> [DownloadItem] {
        guard !query.isEmpty else { return Array(downloads.values) }
        return downloads.values.filter {
            $0.filename.localizedCaseInsensitiveContains(query)
        }
    }

    // MARK: - Scheduling
    func getScheduledDownloads() -> [DownloadItem] {
        downloads.values.filter { $0.status == .scheduled }
    }

    func updateSchedule(id: UUID, newTime: Date) {
        guard var item = downloads[id] else { return }
        item.scheduleTime = newTime
        downloads[id] = item
        persistPending()
        notifyStateChange()
    }

    // MARK: - Internal
    private func moveToHistory(_ item: DownloadItem) {
        history.append(item)
        try? persistence.saveHistory(history)
    }

    private func persistPending() {
        let pending = downloads.values.filter { $0.status != .canceled }
        try? persistence.savePending(Array(pending))
        let schedules = pending.filter { $0.status == .scheduled }
        try? persistence.saveSchedules(Array(schedules))
    }

    nonisolated func notifyStateChange() {
        DownloadManagerState.publisher.send()
    }
}

enum SortField: String, CaseIterable {
    case priority, addedDate, filename, status
}
