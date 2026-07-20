import Foundation
import Combine

final class HistoryViewModel: ObservableObject {
    @Published var items: [DownloadItem] = []

    private let downloadManager: DownloadManager
    private var cancellable: AnyCancellable?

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
