import Foundation
import Combine

final class DownloadsViewModel: ObservableObject {
    @Published var searchText: String = ""
    @Published var sortField: SortField = .priority
    @Published var items: [DownloadItem] = []
    var errorMessage: String?

    private let downloadManager: DownloadManager
    private var cancellable: AnyCancellable?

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
        cancellable = DownloadManagerState.publisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refresh()
            }
        refresh()
    }

    func refresh() {
        Task {
            let items = await downloadManager.activeDownloads
            await MainActor.run {
                self.items = items
            }
        }
    }

    // MARK: - Actions
    func startDownload(url: URL, filename: String, savePath: URL, threads: Int, schedule: Date?) {
        Task {
            let _ = await downloadManager.addDownload(
                url: url, filename: filename, savePath: savePath,
                threadCount: threads, scheduleTime: schedule
            )
            refresh()
        }
    }

    func resume(id: UUID) {
        Task {
            await downloadManager.resumeDownload(id: id)
            refresh()
        }
    }

    func pause(id: UUID) {
        Task {
            await downloadManager.pauseDownload(id: id)
            refresh()
        }
    }

    func cancel(id: UUID) {
        Task {
            await downloadManager.cancelDownload(id: id)
            refresh()
        }
    }

    func delete(id: UUID) {
        Task {
            await downloadManager.deleteDownload(id: id)
            refresh()
        }
    }
}
