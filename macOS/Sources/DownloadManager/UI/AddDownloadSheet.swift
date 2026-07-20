import SwiftUI

struct AddDownloadSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var downloadsVM: DownloadsViewModel
    @EnvironmentObject var settingsVM: SettingsViewModel

    @State private var urlString: String = ""
    @State private var savePath: URL
    @State private var threadCount: Double
    @State private var enableSchedule: Bool = false
    @State private var scheduleDate: Date = Date()
    @State private var errorMessage: String?
    @FocusState private var isURLFocused: Bool

    init() {
        _savePath = State(initialValue: FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads"))
        _threadCount = State(initialValue: 4)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("添加下载")
                .font(.headline)
                .padding(.top, 20)
                .padding(.bottom, 16)

            VStack(alignment: .leading, spacing: 16) {
                // URL field
                VStack(alignment: .leading, spacing: 4) {
                    Text("URL").font(.caption).foregroundColor(.secondary)
                    TextField("https://example.com/file.zip", text: $urlString)
                        .textFieldStyle(.roundedBorder)
                        .focused($isURLFocused)
                        .onChange(of: urlString) { _, _ in errorMessage = nil }
                }

                // Save path
                VStack(alignment: .leading, spacing: 4) {
                    Text("保存路径").font(.caption).foregroundColor(.secondary)
                    HStack(spacing: 8) {
                        TextField("路径", text: .constant(savePath.path))
                            .textFieldStyle(.roundedBorder)
                            .disabled(true)
                        Button("浏览", action: browseForDirectory)
                            .buttonStyle(.bordered)
                    }
                }

                // Thread count
                VStack(alignment: .leading, spacing: 4) {
                    Text("线程数: \(Int(threadCount))").font(.caption).foregroundColor(.secondary)
                    Slider(value: $threadCount, in: 1...32, step: 1)
                }

                // Schedule toggle
                HStack {
                    Toggle(isOn: $enableSchedule) { Text("定时下载").font(.caption) }
                        .toggleStyle(.switch)
                    Spacer()
                }

                if enableSchedule {
                    DatePicker("下载时间", selection: $scheduleDate)
                        .datePickerStyle(.compact)
                }

                // Error
                if let error = errorMessage {
                    Text(error).font(.caption).foregroundColor(.red)
                }
            }
            .padding(.horizontal, 20)

            Spacer()

            Divider()
            HStack {
                Button("取消") { dismiss() }
                    .keyboardShortcut(.escape)
                Spacer()
                Button("开始下载", action: startDownload)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return)
                    .disabled(urlString.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 480, height: 420)
        .onAppear {
            savePath = settingsVM.defaultSavePath
            threadCount = Double(settingsVM.defaultThreadCount)
            isURLFocused = true
        }
    }

    private func browseForDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择下载保存目录"
        if panel.runModal() == .OK, let url = panel.url {
            savePath = url
        }
    }

    private func startDownload() {
        guard !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "请输入下载地址"
            return
        }
        guard let url = URL(string: urlString), url.scheme != nil else {
            errorMessage = "请输入有效的 URL (例如 https://example.com/file.zip)"
            return
        }

        let filename = url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent
        let fullSavePath = savePath.appendingPathComponent(filename)
        downloadsVM.startDownload(
            url: url,
            filename: filename,
            savePath: fullSavePath,
            threads: Int(threadCount),
            schedule: enableSchedule ? scheduleDate : nil
        )
        dismiss()
    }
}
