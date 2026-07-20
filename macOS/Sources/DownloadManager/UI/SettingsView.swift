import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(spacing: 0) {
            // Title
            Text("设置")
                .font(.headline)
                .padding(.top, 20)
                .padding(.bottom, 16)

            Form {
                // Default save path
                VStack(alignment: .leading, spacing: 4) {
                    Text("默认保存路径").font(.caption).foregroundColor(.secondary)
                    HStack(spacing: 8) {
                        TextField("路径", text: .constant(viewModel.defaultSavePath.path))
                            .textFieldStyle(.roundedBorder)
                            .disabled(true)
                        Button("浏览") {
                            browseForDirectory()
                        }
                        .buttonStyle(.bordered)
                    }
                }

                // Default threads
                VStack(alignment: .leading, spacing: 4) {
                    Text("默认线程数: \(viewModel.defaultThreadCount)").font(.caption).foregroundColor(.secondary)
                    Slider(
                        value: Binding(
                            get: { Double(viewModel.defaultThreadCount) },
                            set: { viewModel.defaultThreadCount = Int($0) }
                        ),
                        in: 1...32,
                        step: 1
                    )
                }

                // Language
                Picker("语言", selection: Binding(get: { viewModel.language }, set: { viewModel.language = $0 })) {
                    Text("中文").tag(Language.zhCN)
                    Text("English").tag(Language.enUS)
                }
                .pickerStyle(.menu)

                // Notify on complete
                Toggle(isOn: Binding(get: { viewModel.notifyOnComplete }, set: { viewModel.notifyOnComplete = $0 })) {
                    Text("下载完成时通知")
                }
                .toggleStyle(.switch)
            }
            .formStyle(.grouped)
            .padding(.horizontal, 16)

            Spacer()

            // Close button
            HStack {
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.escape)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: 480, height: 380)
    }

    private func browseForDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "选择默认下载保存目录"
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.defaultSavePath = url
        }
    }
}
