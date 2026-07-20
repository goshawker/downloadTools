import SwiftUI

struct ContentView: View {
    @State private var selectedTab: Tab = .downloads
    @State private var showSettings = false
    @EnvironmentObject private var downloadsVM: DownloadsViewModel
    @EnvironmentObject private var historyVM: HistoryViewModel
    @EnvironmentObject private var settingsVM: SettingsViewModel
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
            .overlay(alignment: .bottom) { Divider() }

            // Content
            switch selectedTab {
            case .downloads: DownloadsView()
            case .history: HistoryView()
            }
        }
        .frame(minWidth: 700, minHeight: 500)
        .sheet(isPresented: $showSettings) { SettingsView() }
    }

    private func tabLabel(_ tab: Tab) -> String {
        let isZH = locale.identifier.lowercased().hasPrefix("zh")
        switch tab {
        case .downloads: return isZH ? "下载列表" : "Downloads"
        case .history: return isZH ? "历史记录" : "History"
        }
    }
}
