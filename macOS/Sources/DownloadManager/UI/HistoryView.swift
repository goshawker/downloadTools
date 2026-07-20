import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var viewModel: HistoryViewModel

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.items.isEmpty {
                Spacer()
                VStack(spacing: 16) {
                    Image(systemName: "clock").font(.system(size: 48)).foregroundColor(.secondary.opacity(0.5))
                    Text("暂无历史记录").font(.title3).foregroundColor(.secondary)
                    Text("完成的下载将显示在这里").foregroundColor(.secondary.opacity(0.7))
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.items) { item in
                            HistoryRowView(item: item, onDelete: { viewModel.remove(id: item.id) })
                            Divider()
                        }
                    }
                }
            }
        }
        .toolbar {
            if !viewModel.items.isEmpty {
                ToolbarItemGroup {
                    Button(role: .destructive) {
                        viewModel.clearAll()
                    } label: {
                        Label("Clear All", systemImage: "trash")
                    }
                    .foregroundColor(.red)
                }
            }
        }
    }
}

// MARK: - History Row

private struct HistoryRowView: View {
    let item: DownloadItem
    let onDelete: () -> Void

    @EnvironmentObject var viewModel: HistoryViewModel

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            // Status icon
            Image(systemName: iconName)
                .foregroundColor(iconColor)
                .frame(width: 24)

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(item.filename)
                    .lineLimit(1)
                    .fontWeight(.medium)
                HStack(spacing: 8) {
                    Text(formatBytes(item.totalBytes))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let date = item.endTime ?? item.startTime {
                        Text(dateFormatter.string(from: date))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    if let duration = formattedDuration {
                        Text(duration)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            // Status badge
            Text(statusLabel)
                .font(.caption)
                .foregroundColor(iconColor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(iconColor.opacity(0.12))
                .cornerRadius(4)

            // Delete button
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var iconName: String {
        switch item.status {
        case .completed: return "checkmark.circle"
        case .failed: return "exclamationmark.circle"
        case .canceled: return "xmark.circle"
        default: return "questionmark.circle"
        }
    }

    private var iconColor: Color {
        switch item.status {
        case .completed: return .green
        case .failed: return .red
        case .canceled: return .gray
        default: return .secondary
        }
    }

    private var statusLabel: String {
        switch item.status {
        case .completed: return "已完成"
        case .failed: return "错误"
        case .canceled: return "已取消"
        default: return ""
        }
    }

    private var formattedDuration: String? {
        guard let start = item.startTime, let end = item.endTime else { return nil }
        let interval = end.timeIntervalSince(start)
        let totalSecs = Int(interval)
        guard totalSecs > 0 else { return nil }
        let hours = totalSecs / 3600
        let mins = (totalSecs % 3600) / 60
        let secs = totalSecs % 60
        if hours > 0 {
            return "\(hours)h \(mins)m"
        } else if mins > 0 {
            return "\(mins)m \(secs)s"
        } else {
            return "\(secs)s"
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
