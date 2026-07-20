import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject var viewModel: DownloadsViewModel
    @State private var showAddSheet = false
    @State private var showLogViewer = false

    var body: some View {
        VStack(spacing: 0) {
            // Search bar + actions bar
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("搜索下载...", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                if !viewModel.searchText.isEmpty {
                    Button(action: { viewModel.searchText = "" }) {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Picker("排序", selection: $viewModel.sortField) {
                    Text("优先级").tag(SortField.priority)
                    Text("日期").tag(SortField.addedDate)
                    Text("文件名").tag(SortField.filename)
                    Text("状态").tag(SortField.status)
                }
                .pickerStyle(.menu).frame(width: 120)
            }
            .padding(8)
            .background(Color(.controlBackgroundColor))
            Divider()

            let items = viewModel.filteredItems
            if items.isEmpty {
                Spacer()
                VStack(spacing: 16) {
                    Image(systemName: "arrow.down.circle").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.5))
                    Text("暂无下载任务").font(.title3).foregroundColor(.secondary)
                    Text("点击下方按钮添加下载链接").foregroundColor(.secondary.opacity(0.7))
                    Button("添加下载") { showAddSheet = true }.buttonStyle(.borderedProminent)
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

            // Bottom action bar (always visible)
            Divider()
            HStack {
                Button(action: { showAddSheet = true }) {
                    Label("添加下载", systemImage: "plus")
                }
                .buttonStyle(.bordered)
                Button(action: {
                    if let urlString = NSPasteboard.general.string(forType: .string),
                       URL(string: urlString) != nil {
                        showAddSheet = true
                    }
                }) {
                    Label("粘贴 URL", systemImage: "clipboard")
                }
                .buttonStyle(.bordered)
                Spacer()
                Button(action: { showLogViewer.toggle() }) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("查看日志")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .sheet(isPresented: $showAddSheet) { AddDownloadSheet() }
        .sheet(isPresented: $showLogViewer) { LogViewerSheet() }
    }
}
