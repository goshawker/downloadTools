import Foundation
import Combine

final class SettingsViewModel: ObservableObject {
    @Published var defaultThreadCount: Int {
        didSet { save() }
    }
    @Published var defaultSavePath: URL {
        didSet { save() }
    }
    @Published var language: Language {
        didSet { save() }
    }
    @Published var notifyOnComplete: Bool {
        didSet { save() }
    }

    private let persistence: PersistenceService

    init(persistence: PersistenceService) {
        self.persistence = persistence
        let loaded = (try? persistence.loadSettings()) ?? AppSettings()
        self.defaultThreadCount = loaded.defaultThreadCount
        self.defaultSavePath = loaded.defaultSavePath
        self.language = loaded.language
        self.notifyOnComplete = loaded.notifyOnComplete
    }

    func save() {
        let s = AppSettings()
        s.defaultThreadCount = defaultThreadCount
        s.defaultSavePath = defaultSavePath
        s.language = language
        s.notifyOnComplete = notifyOnComplete
        try? persistence.saveSettings(s)
    }
}
