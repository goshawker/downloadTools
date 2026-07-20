import SwiftUI

struct DownloadRowView: View {
    let item: DownloadItem
    @EnvironmentObject var viewModel: DownloadsViewModel
    @State private var showDetails = false

    var body: some View {
        VStack(spacing: 4) {
            // Header row
            HStack {
                Image(systemName: "doc").foregroundColor(colorForStatus(item.status)).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.filename).lineLimit(1).fontWeight(.medium)
                    if showDetails {
                        Text(item.url.absoluteString).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                if item.status == .downloading {
                    Text(formatSpeed(item.speed)).font(.caption).foregroundColor(.secondary).monospacedDigit()
                }
                Text(statusLabel(item.status)).font(.caption).foregroundColor(colorForStatus(item.status))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(colorForStatus(item.status).opacity(0.12)).cornerRadius(4)
            }

            // Progress
            if item.totalBytes > 0 {
                ProgressView(value: Double(item.downloadedBytes) / Double(item.totalBytes))
                    .tint(colorForStatus(item.status))
                HStack {
                    Text("\(formatBytes(item.downloadedBytes)) / \(formatBytes(item.totalBytes))")
                        .font(.caption2).foregroundColor(.secondary)
                    Spacer()
                    if item.totalBytes > 0 {
                        Text(String(format: "%.1f%%", Double(item.downloadedBytes) / Double(item.totalBytes) * 100))
                            .font(.caption2).foregroundColor(.secondary).monospacedDigit()
                    }
                }
            }

            // Actions
            HStack {
                Button(action: { showDetails.toggle() }) {
                    Image(systemName: showDetails ? "chevron.up" : "chevron.down").font(.caption)
                }.buttonStyle(.plain).foregroundColor(.secondary)
                Spacer()
                Group {
                    switch item.status {
                    case .downloading:
                        actionButton("pause.fill", .orange) { viewModel.pause(id: item.id) }
                        actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                    case .paused:
                        actionButton("play.fill", .green) { viewModel.resume(id: item.id) }
                        actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                    case .completed, .failed, .canceled:
                        actionButton("trash", .secondary) { viewModel.delete(id: item.id) }
                    case .scheduled:
                        actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                    case .pending:
                        actionButton("xmark", .red) { viewModel.cancel(id: item.id) }
                    }
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private func actionButton(_ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.caption).foregroundColor(color)
                .frame(width: 28, height: 28).background(color.opacity(0.1)).cornerRadius(6)
        }.buttonStyle(.plain)
    }

    private func colorForStatus(_ status: DownloadStatus) -> Color {
        switch status {
        case .downloading: return .blue
        case .paused: return .orange
        case .completed: return .green
        case .failed: return .red
        case .canceled: return .gray
        case .scheduled: return .purple
        case .pending: return .secondary
        }
    }

    private func statusLabel(_ status: DownloadStatus) -> String {
        switch status {
        case .downloading: return "下载中"
        case .paused: return "已暂停"
        case .completed: return "已完成"
        case .failed: return "错误"
        case .canceled: return "已取消"
        case .scheduled: return "定时"
        case .pending: return "等待中"
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func formatSpeed(_ speed: Double) -> String {
        speed <= 0 ? "--/s" : formatBytes(Int64(speed)) + "/s"
    }
}
