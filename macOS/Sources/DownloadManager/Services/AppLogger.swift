import Foundation

/// Simple in-app logger that stores messages in memory and optionally to disk.
/// Accessible globally so the UI can display real-time logs.
final class AppLogger: @unchecked Sendable {
    static let shared = AppLogger()

    private var messages: [(Date, String)] = []
    private let queue = DispatchQueue(label: "com.dm.logger")
    private let maxMessages = 500
    private var logFile: URL?

    private init() {
        // Try to write logs to a file in ~/.download-manager/
        if let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dmDir = dir.appendingPathComponent("com.dm.app")
            try? FileManager.default.createDirectory(at: dmDir, withIntermediateDirectories: true)
            logFile = dmDir.appendingPathComponent("download-manager.log")
            // Write a startup marker
            try? "[\(Date())] === App Started ===\n".data(using: .utf8)?.write(to: logFile!)
        }
    }

    func log(_ message: String) {
        let entry = "[\(ISO8601DateFormatter().string(from: Date()))] \(message)"
        queue.sync {
            messages.append((Date(), message))
            if messages.count > maxMessages { messages.removeFirst(messages.count - maxMessages) }
            // Also write to file
            if let logFile = logFile, let data = (entry + "\n").data(using: .utf8) {
                if let handle = try? FileHandle(forWritingTo: logFile) {
                    handle.seekToEndOfFile()
                    handle.write(data)
                    try? handle.close()
                } else {
                    try? data.write(to: logFile, options: .atomic)
                }
            }
        }
        // Also print so it shows if app is run from terminal
        print(entry)
    }

    func getLogs() -> [(Date, String)] {
        queue.sync { Array(messages) }
    }

    func clear() {
        queue.sync { messages.removeAll() }
    }
}
