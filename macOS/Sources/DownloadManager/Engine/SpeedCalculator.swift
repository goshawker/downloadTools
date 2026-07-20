import Foundation

final class SpeedCalculator: @unchecked Sendable {
    private let windowSeconds: TimeInterval
    private var samples: [(bytes: Int64, time: Date)] = []
    private var totalSamplesAdded: Int = 0

    init(windowSeconds: TimeInterval = 3) {
        self.windowSeconds = windowSeconds
    }

    func addSample(bytes: Int64, at time: Date = Date()) {
        samples.append((bytes, time))
        totalSamplesAdded += 1
        let cutoff = time.addingTimeInterval(-windowSeconds)
        samples.removeAll { $0.time < cutoff }
    }

    func averageSpeed(at time: Date = Date()) -> Double {
        let cutoff = time.addingTimeInterval(-windowSeconds)
        let recent = samples.filter { $0.time >= cutoff }
        guard recent.count >= 2 else {
            // If we've never had at least 2 samples, we can't compute a speed
            guard totalSamplesAdded >= 2 else { return 0 }
            // Samples existed but were pruned; return the raw bytes as a best estimate
            return recent.last.map { Double($0.bytes) } ?? 0
        }
        guard let first = recent.first, let last = recent.last else { return 0 }
        let deltaBytes = Double(last.bytes - first.bytes)
        let deltaTime = last.time.timeIntervalSince(first.time)
        guard deltaTime > 0 else { return 0 }
        return deltaBytes / deltaTime
    }

    func reset() {
        samples.removeAll()
        totalSamplesAdded = 0
    }
}
