import Foundation

enum Language: String, Codable, Sendable {
    case zhCN = "zh-CN"
    case enUS = "en-US"
}

@Observable
final class AppSettings: Codable {
    var defaultThreadCount: Int = 4
    var defaultSavePath: URL
    var language: Language = .zhCN
    var notifyOnComplete: Bool = true

    enum CodingKeys: String, CodingKey {
        case defaultThreadCount, defaultSavePath, language, notifyOnComplete
    }

    init() {
        self.defaultSavePath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads")
    }

    // Manual Codable conformance for URL
    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultThreadCount = try container.decodeIfPresent(Int.self, forKey: .defaultThreadCount) ?? 4
        let path = try container.decodeIfPresent(String.self, forKey: .defaultSavePath) ?? ""
        defaultSavePath = URL(fileURLWithPath: path.isEmpty ?
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path : path)
        language = try container.decodeIfPresent(Language.self, forKey: .language) ?? .zhCN
        notifyOnComplete = try container.decodeIfPresent(Bool.self, forKey: .notifyOnComplete) ?? true
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(defaultThreadCount, forKey: .defaultThreadCount)
        try container.encode(defaultSavePath.path, forKey: .defaultSavePath)
        try container.encode(language, forKey: .language)
        try container.encode(notifyOnComplete, forKey: .notifyOnComplete)
    }
}
