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
        // Initialize tray ASAP (before any delegate callbacks)
        TrayService.shared.setup()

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
                .environmentObject(downloadsViewModel)
                .environmentObject(historyViewModel)
                .environmentObject(settingsViewModel)
                .frame(minWidth: 700, minHeight: 500)
        }
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
    }
}
