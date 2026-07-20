import Foundation
import os.log

struct ChunkInfo: Codable, Equatable, Sendable {
    let index: Int
    let startByte: Int64
    let endByte: Int64
    var status: ChunkStatus = .pending
}

enum ChunkStatus: String, Codable, Sendable {
    case pending, active, completed, failed
}

struct ChunkMetadata: Codable, Sendable {
    let chunks: [ChunkInfo]
}

enum DownloadError: LocalizedError, Sendable {
    case noFileSize
    case invalidResponse(statusCode: Int)
    case chunkFailed(index: Int, error: String)
    case cancelled
    case fileSystemError(String)

    var errorDescription: String? {
        switch self {
        case .noFileSize: return "Cannot determine file size"
        case .invalidResponse(let code): return "Invalid server response: \(code)"
        case .chunkFailed(let i, let e): return "Chunk \(i) failed: \(e)"
        case .cancelled: return "Download cancelled"
        case .fileSystemError(let s): return "File system error: \(s)"
        }
    }
}

actor DownloadTask {
    let id: UUID
    let itemID: UUID
    let url: URL
    let savePath: URL
    var totalBytes: Int64
    let threadCount: Int
    private(set) var chunkProgress: [Int64] = []
    private(set) var chunks: [ChunkInfo] = []
    private var isCancelled = false
    private var onProgress: (@Sendable (UUID, Int64, Int64) -> Void)?
    private var onCompletion: (@Sendable (UUID, Error?) -> Void)?
    private var onFilename: (@Sendable (String) -> Void)?
    private var filenameReported = false

    init(itemID: UUID, url: URL, savePath: URL, totalBytes: Int64 = 0, threadCount: Int = 4) {
        self.id = UUID()
        self.itemID = itemID
        self.url = url
        self.savePath = savePath
        self.totalBytes = totalBytes
        self.threadCount = max(1, min(threadCount, 32))
    }

    func start(
        onProgress: (@Sendable (UUID, Int64, Int64) -> Void)? = nil,
        onCompletion: (@Sendable (UUID, Error?) -> Void)? = nil,
        onFilename: (@Sendable (String) -> Void)? = nil
    ) async {
        self.onProgress = onProgress
        self.onCompletion = onCompletion
        self.onFilename = onFilename
        self.filenameReported = false
        AppLogger.shared.log("DownloadTask.start() entered for \(self.url.lastPathComponent)")
        os_log(.info, "[DownloadTask] start() for %{public}@", self.url.lastPathComponent)
        do {
            AppLogger.shared.log("DownloadTask: probing server...")
            os_log(.info, "[DownloadTask] Probing server...")
            let (fileSize, supportsRange, serverFilename) = try await probeServer()
            if let name = serverFilename, !name.isEmpty {
                onFilename?(name)
            }
            self.totalBytes = fileSize
            AppLogger.shared.log("DownloadTask: server size=\(fileSize), range=\(supportsRange)")
            os_log(.info, "[DownloadTask] Server: size=%lld, range=%{bool}d", fileSize, supportsRange)

            let tempDir = savePath.deletingLastPathComponent()
                .appendingPathComponent(".\(savePath.lastPathComponent).tmp")
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

            if supportsRange && fileSize > 0 && threadCount > 1 {
                // Multi-threaded: download chunks sequentially (not parallel) for reliability
                let chunks = planChunks(totalBytes: fileSize, threadCount: threadCount)
                AppLogger.shared.log("DownloadTask: \(chunks.count) chunks, starting sequential download...")

                for chunk in chunks where !isCancelled {
                    AppLogger.shared.log("DownloadTask: chunk \(chunk.index) (\(chunk.startByte)-\(chunk.endByte), size=\(chunk.endByte - chunk.startByte))")
                    try await downloadChunk(chunk, tempDir: tempDir)
                    AppLogger.shared.log("DownloadTask: chunk \(chunk.index) complete")
                }

                guard !isCancelled else { throw DownloadError.cancelled }
                AppLogger.shared.log("DownloadTask: all chunks complete, assembling...")
                try assembleFile(from: chunks, tempDir: tempDir)
            } else {
                // Single-thread fallback
                os_log(.info, "[DownloadTask] Single-thread fallback...")
                try await downloadSingleStream(tempDir: tempDir, fileSize: fileSize)
            }

            guard !isCancelled else { throw DownloadError.cancelled }
            let outExists = FileManager.default.fileExists(atPath: savePath.path)
            let outSize = outExists ? (try? FileManager.default.attributesOfItem(atPath: savePath.path)[.size] as? UInt64 ?? 0) ?? 0 : 0
            AppLogger.shared.log("DownloadTask: Success! File at \(savePath.path) exists=\(outExists) size=\(outSize)")
            os_log(.info, "[DownloadTask] Success!")
            try? FileManager.default.removeItem(at: tempDir)
            onCompletion?(itemID, nil)

        } catch {
            let desc = error.localizedDescription
            AppLogger.shared.log("DownloadTask: FAILED - \(desc)")
            os_log(.info, "[DownloadTask] Failed: \(desc)")
            if isCancelled {
                onCompletion?(itemID, DownloadError.cancelled)
            } else if let urlErr = error as? URLError {
                let phase = urlErr.code == .timedOut ? "Connection timed out" : "Network error (\(urlErr.code.rawValue))"
                onCompletion?(itemID, DownloadError.chunkFailed(index: -1, error: phase + ": \(desc)"))
            } else if let downloadErr = error as? DownloadError {
                onCompletion?(itemID, downloadErr)
            } else {
                onCompletion?(itemID, DownloadError.chunkFailed(index: -1, error: desc))
            }
        }
    }

    func cancel() { isCancelled = true }
    var cancelled: Bool { isCancelled }

    // MARK: - Chunk Planning

    func planChunks(totalBytes: Int64, threadCount: Int) -> [ChunkInfo] {
        guard totalBytes > 0, threadCount > 0 else { return [] }
        let baseSize = totalBytes / Int64(threadCount)
        let remainder = totalBytes % Int64(threadCount)
        var result: [ChunkInfo] = []
        var offset: Int64 = 0
        for i in 0..<threadCount {
            let size = baseSize + (Int64(i) < remainder ? 1 : 0)
            result.append(ChunkInfo(index: i, startByte: offset, endByte: offset + size))
            offset += size
        }
        self.chunks = result
        self.chunkProgress = result.map { _ in 0 }
        return result
    }

    func aggregateProgress() -> Int64 { chunkProgress.reduce(0, +) }

    #if DEBUG
    func simulateProgress(_ progress: [Int64]) { self.chunkProgress = progress }
    #endif

    func loadResumeState(from partFile: URL) -> [ChunkInfo]? {
        guard let data = try? Data(contentsOf: partFile) else { return nil }
        guard let metadata = try? JSONDecoder().decode(ChunkMetadata.self, from: data) else { return nil }
        self.chunks = metadata.chunks
        self.chunkProgress = metadata.chunks.map { $0.status == .completed ? ($0.endByte - $0.startByte) : 0 }
        return metadata.chunks
    }

    // MARK: - Private

    private func probeServer() async throws -> (Int64, Bool, String?) {
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 30
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")

        AppLogger.shared.log("probeServer: HEAD request...")
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            AppLogger.shared.log("probeServer: not an HTTP response")
            throw DownloadError.invalidResponse(statusCode: -1)
        }
        AppLogger.shared.log("probeServer: HEAD status=\(httpResponse.statusCode)")

        // Only trust HEAD response if status is 200 (non-200 means HEAD not supported)
        guard httpResponse.statusCode == 200 else {
            AppLogger.shared.log("probeServer: HEAD returned \(httpResponse.statusCode), trying GET Range probe...")
            var rangeReq = URLRequest(url: url)
            rangeReq.timeoutInterval = 30
            rangeReq.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            rangeReq.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            let (data, rangeRes) = try await URLSession.shared.data(for: rangeReq)
            guard let http = rangeRes as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                AppLogger.shared.log("probeServer: Range probe also failed")
                throw DownloadError.noFileSize
            }
            let supportsRange = http.statusCode == 206
            // Try Content-Range first for real file size, fall back to Content-Length
            var realSize: Int64 = 0
            if let contentRange = http.value(forHTTPHeaderField: "Content-Range") {
                realSize = extractContentRangeTotal(contentRange)
            }
            if realSize <= 0, let contentLength = http.value(forHTTPHeaderField: "Content-Length") {
                realSize = Int64(contentLength) ?? 0
            }
            if realSize <= 0 {
                // Count actual data + estimate from Content-Range
                let count = http.value(forHTTPHeaderField: "Content-Length").flatMap(Int64.init) ?? Int64(data.count)
                AppLogger.shared.log("probeServer: estimating size from response = \(count)")
                realSize = count
            }
            let serverName = extractFilename(from: http.value(forHTTPHeaderField: "Content-Disposition"))
            AppLogger.shared.log("probeServer: Range probe size=\(realSize), range=\(supportsRange), filename=\(serverName ?? "nil")")
            return (realSize, supportsRange, serverName)
        }

        // Extract server-provided filename from Content-Disposition
        let serverFilename = extractFilename(from: httpResponse.value(forHTTPHeaderField: "Content-Disposition"))

        let supportsRange = httpResponse.value(forHTTPHeaderField: "Accept-Ranges") == "bytes"

        if let contentLength = httpResponse.value(forHTTPHeaderField: "Content-Length"),
           let size = Int64(contentLength) {
            AppLogger.shared.log("probeServer: Content-Length=\(size), Range=\(supportsRange), filename=\(serverFilename ?? "nil")")
            return (size, supportsRange, serverFilename)
        }

        // Try Range request to probe
        AppLogger.shared.log("probeServer: no Content-Length, trying Range probe...")
        var rangeRequest = URLRequest(url: url)
        rangeRequest.timeoutInterval = 30
        rangeRequest.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        rangeRequest.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        let (_, rangeResponse) = try await URLSession.shared.data(for: rangeRequest)
        guard let http = rangeResponse as? HTTPURLResponse,
              http.statusCode == 206,
              let contentRange = http.value(forHTTPHeaderField: "Content-Range") else {
            throw DownloadError.noFileSize
        }

        let size = extractContentRangeTotal(contentRange)
        guard size > 0 else { throw DownloadError.noFileSize }
        return (size, true, nil)
    }

    /// Extract filename from Content-Disposition header: "attachment; filename=\"file.dmg\"" or "attachment; filename=file.dmg"
    private func extractFilename(from disposition: String?) -> String? {
        guard let disposition = disposition else { return nil }
        let patterns = [
            try? NSRegularExpression(pattern: "filename\\*?=(?:UTF-8'')?\"?([^\";]+)\"?;?"),
            try? NSRegularExpression(pattern: "filename\\*?=(?:UTF-8'')?([^\\s;\"]+)")
        ]
        for regex in patterns {
            guard let regex = regex else { continue }
            if let match = regex.firstMatch(in: disposition, range: NSRange(location: 0, length: disposition.utf16.count)),
               let range = Range(match.range(at: 1), in: disposition) {
                return String(disposition[range])
                    .trimmingCharacters(in: .whitespaces)
                    .removingPercentEncoding
            }
        }
        return nil
    }

    private func extractContentRangeTotal(_ contentRange: String) -> Int64 {
        guard let regex = try? NSRegularExpression(pattern: "/\\d+$"),
              let match = regex.firstMatch(in: contentRange, range: NSRange(location: 0, length: contentRange.utf16.count)),
              let range = Range(match.range, in: contentRange) else {
            return -1
        }
        let numStr = contentRange[range].dropFirst()
        return Int64(numStr) ?? -1
    }

    private func downloadChunk(_ chunk: ChunkInfo, tempDir: URL) async throws {
        guard !isCancelled else { throw DownloadError.cancelled }

        let maxRetries = 1
        var lastError: Error?

        for attempt in 1...maxRetries {
            guard !isCancelled else { throw DownloadError.cancelled }

            do {
                if let idx = chunks.firstIndex(where: { $0.index == chunk.index }) {
                    chunks[idx].status = .active
                }

                let chunkFile = tempDir.appendingPathComponent("chunk-\(chunk.index)")

                var request = URLRequest(url: url)
                request.timeoutInterval = 1800 // 30 min per chunk (enough for 32MB at slow speeds)
                request.setValue("bytes=\(chunk.startByte)-\(chunk.endByte - 1)", forHTTPHeaderField: "Range")
                request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")

                AppLogger.shared.log("DownloadTask: chunk \(chunk.index) connecting...")
                let (asyncBytes, response) = try await URLSession.shared.bytes(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw DownloadError.invalidResponse(statusCode: -1)
                }
                guard http.statusCode == 206 || http.statusCode == 200 else {
                    AppLogger.shared.log("DownloadTask: chunk \(chunk.index) unexpected HTTP \(http.statusCode)")
                    throw DownloadError.invalidResponse(statusCode: http.statusCode)
                }
                // Extract filename from Content-Disposition on first chunk
                if chunk.index == 0 {
                    let disposition = http.value(forHTTPHeaderField: "Content-Disposition")
                    AppLogger.shared.log("DEBUG: chunk0 Content-Disposition header: \(disposition ?? "nil")")
                    if !filenameReported, let disposition = disposition,
                       let name = extractFilename(from: disposition), !name.isEmpty {
                        filenameReported = true
                        AppLogger.shared.log("DEBUG: extracted filename: \(name)")
                        onFilename?(name)
                    }
                }

                if !FileManager.default.fileExists(atPath: chunkFile.path) {
                    FileManager.default.createFile(atPath: chunkFile.path, contents: nil)
                }
                let handle = try FileHandle(forWritingTo: chunkFile)
                var buf = Data()
                var written: Int64 = 0
                for try await byte in asyncBytes {
                    if isCancelled { try handle.close(); throw DownloadError.cancelled }
                    buf.append(byte)
                    if buf.count >= 65536 {
                        try handle.write(contentsOf: buf)
                        written += Int64(buf.count)
                        chunkProgress[chunk.index] = written
                        buf.removeAll()
                        onProgress?(itemID, aggregateProgress(), self.totalBytes)
                    }
                }
                if !buf.isEmpty {
                    try handle.write(contentsOf: buf)
                    written += Int64(buf.count)
                    chunkProgress[chunk.index] = written
                    onProgress?(itemID, aggregateProgress(), self.totalBytes)
                }
                try handle.close()

                AppLogger.shared.log("DownloadTask: chunk \(chunk.index) complete")
                if let idx = chunks.firstIndex(where: { $0.index == chunk.index }) {
                    chunks[idx].status = .completed
                }
                return // success

            } catch {
                lastError = error
                print("[chunk \(chunk.index)] Attempt \(attempt) failed: \(error.localizedDescription)")
                if let idx = chunks.firstIndex(where: { $0.index == chunk.index }) {
                    chunks[idx].status = .failed
                }
                if attempt < maxRetries {
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            }
        }
        throw DownloadError.chunkFailed(index: chunk.index, error: lastError?.localizedDescription ?? "Unknown")
    }

    private func downloadSingleStream(tempDir: URL, fileSize: Int64) async throws {
        let tempFile = tempDir.appendingPathComponent("stream")
        var request = URLRequest(url: url)
        request.timeoutInterval = 1800
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")

        AppLogger.shared.log("downloadSingleStream: getting data...")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw DownloadError.invalidResponse(statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1)
        }

        // Use real file size from GET response (HEAD may have returned error)
        let realSize: Int64
        if let cl = http.value(forHTTPHeaderField: "Content-Length"), let s = Int64(cl), s > 0 {
            realSize = s
        } else {
            realSize = Int64(data.count)
        }
        self.totalBytes = realSize

        // Extract filename from Content-Disposition on actual data response
        if !filenameReported {
            let disposition = http.value(forHTTPHeaderField: "Content-Disposition")
            AppLogger.shared.log("DEBUG: singleStream Content-Disposition: \(disposition ?? "nil")")
            if let disposition = disposition, let name = extractFilename(from: disposition), !name.isEmpty {
                filenameReported = true
                AppLogger.shared.log("DEBUG: singleStream extracted filename: \(name)")
                onFilename?(name)
            }
        }

        try data.write(to: tempFile)
        let bytes = Int64(data.count)
        onProgress?(itemID, bytes, realSize)
        try FileManager.default.moveItem(at: tempFile, to: savePath)
        AppLogger.shared.log("downloadSingleStream: complete (\(bytes) bytes)")
    }

    private func assembleFile(from chunks: [ChunkInfo], tempDir: URL) throws {
        let sortedChunks = chunks.sorted { $0.index < $1.index }
        if FileManager.default.fileExists(atPath: savePath.path) {
            try FileManager.default.removeItem(at: savePath)
        }
        FileManager.default.createFile(atPath: savePath.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: savePath)
        for chunk in sortedChunks {
            let chunkFile = tempDir.appendingPathComponent("chunk-\(chunk.index)")
            guard FileManager.default.fileExists(atPath: chunkFile.path) else {
                try outputHandle.close()
                throw DownloadError.fileSystemError("Missing chunk file: \(chunkFile.lastPathComponent)")
            }
            let data = try Data(contentsOf: chunkFile)
            try outputHandle.write(contentsOf: data)
        }
        try outputHandle.close()
    }
}
