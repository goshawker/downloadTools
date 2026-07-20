import SwiftUI

struct LogViewerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var logs: [(Date, String)] = []
    @State private var autoRefresh = true
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("运行日志").font(.headline)
                Spacer()
                Toggle("自动刷新", isOn: $autoRefresh).toggleStyle(.switch).font(.caption)
                Button("复制") {
                    let text = logs.map { $0.1 }.joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                .buttonStyle(.bordered)
                Button("清空") {
                    AppLogger.shared.clear()
                    logs = []
                }
                .buttonStyle(.bordered)
                Button("关闭") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(8)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(logs.enumerated()), id: \.offset) { _, entry in
                            Text(entry.1)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(logColor(entry.1))
                                .lineLimit(3)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(8)
                }
                .background(Color(.textBackgroundColor))
                .onChange(of: logs.count) { _, _ in
                    if autoRefresh, let last = logs.last {
                        // Scroll to bottom is implicit since we use id
                    }
                }
            }
        }
        .frame(width: 680, height: 400)
        .onReceive(timer) { _ in
            if autoRefresh {
                logs = AppLogger.shared.getLogs()
            }
        }
        .onAppear {
            logs = AppLogger.shared.getLogs()
        }
    }

    private func logColor(_ entry: String) -> Color {
        if entry.contains("FAILED") || entry.contains("error") || entry.contains("Error") {
            return .red
        }
        if entry.contains("completed") || entry.contains("Success") {
            return .green
        }
        return .primary
    }
}
