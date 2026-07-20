# macOS Native Download Manager — Architecture Design

## Overview

Rebuild the existing Electron + React + TypeScript download manager as a native macOS app using SwiftUI (macOS 14+). The app supports multi-threaded HTTP downloads with resume, download history, system tray integration, i18n (zh-CN/en-US), and the following new features: download list search, system notifications, Dock icon progress, scheduled downloads, and queue priority.

## Architecture

**Pattern:** MVVM with Swift Concurrency (async/await) + `@Observable`

```
Views → ViewModels → DownloadManager (actor) → URLSession Data Tasks
                        ↕
              PersistenceService (JSON on disk)
                        ↕
              AppKit Integration (Tray/Dock/Notifications)
```

## Project Structure

```
DownloadManager/
├── App/
│   ├── DownloadManagerApp.swift          # @main, WindowGroup
│   ├── AppDelegate.swift                  # NSApplicationDelegate, tray/Dock
│   └── ContentView.swift                  # Root tab view
├── UI/
│   ├── Views/
│   │   ├── DownloadsView.swift            # Main download list
│   │   ├── DownloadRowView.swift          # Individual download row
│   │   ├── HistoryView.swift              # History panel
│   │   ├── AddDownloadSheet.swift         # Add download sheet
│   │   └── SettingsView.swift             # Settings sheet
│   └── ViewModels/
│       ├── DownloadsViewModel.swift       # List state + search + sort
│       ├── HistoryViewModel.swift
│       └── SettingsViewModel.swift
├── Engine/
│   ├── DownloadManager.swift              # Central orchestrator
│   ├── DownloadTask.swift                 # Individual download task
│   └── SpeedCalculator.swift              # Sliding-window speed
├── Models/
│   ├── DownloadItem.swift                 # @Observable model
│   ├── HistoryRecord.swift
│   └── AppSettings.swift
├── Services/
│   ├── PersistenceService.swift           # JSON read/write
│   ├── NotificationService.swift          # UNUserNotificationCenter
│   ├── DockProgressService.swift          # NSDockTile
│   ├── TrayService.swift                  # NSStatusBarButton
│   └── ScheduleService.swift             # Timer + schedules.json
└── Resources/
    └── Localizable.xcstrings              # String Catalog
```

## Data Models

```swift
@Observable final class DownloadItem: Identifiable, Codable {
    let id: UUID
    var url: URL
    var filename: String
    var savePath: URL
    var totalBytes: Int64
    var downloadedBytes: Int64
    var speed: Double          // bytes/s
    var status: DownloadStatus
    var threadCount: Int       // default 4, range 1–32
    var startTime: Date?
    var endTime: Date?
    var errorMessage: String?
    var scheduleTime: Date?    // scheduled start
    var priority: Int          // higher = earlier in queue
}

enum DownloadStatus: String, Codable {
    case pending, downloading, paused, completed, failed, canceled, scheduled
}

@Observable final class AppSettings: Codable {
    var defaultThreadCount: Int = 4
    var defaultSavePath: URL
    var language: Language = .zhCN
    var notifyOnComplete: Bool = true
}

enum Language: String, Codable { case zhCN, enUS }
```

## Download Engine

**Core flow** (same multi-threaded chunked approach as current engine.ts):

1. **HEAD request** → detect `Accept-Ranges`, extract `Content-Length`, get file size
2. **Chunk planning** → divide `[0, totalBytes)` into `threadCount` intervals
3. **Concurrent download** → N × `URLSession.dataTask` with `Range: bytes=X-Y` headers
4. **Progress aggregation** → sum chunk progress, sliding-window speed calc (1s window)
5. **Resume** → `.part` file stores `[downloaded byte ranges]` metadata; on resume skip completed ranges
6. **Retry** → single retry per chunk after 1s delay; max 3 per task
7. **Fallback** → if no `Content-Length` or `Accept-Ranges`, single-thread streaming mode

**State management:** DownloadManager is an `actor` (serial queue). State mutations via `@Observable` published properties; ViewModels observe through `@Environment`.

## UI Layout

```
┌──────────────────────────────────────────────────┐
│  [🔄 Downloads]  [📋 History]                     │
│  ┌──────────────────────────────────────────────┐ │
│  │ 🔍 Search downloads...                       │ │
│  │ ┌──────────────────────────────────────────┐ │ │
│  │ │ 📄 filename.zip           Status/Speed   │ │ │
│  │ │ ████████████████░░░░░ 65.2%  12.3MB/s   │ │ │
│  │ │ 45.2 MB / 72.0 MB    [Pause] [Cancel]   │ │ │
│  │ └──────────────────────────────────────────┘ │ │
│  │ [+ Add]  [+ Paste URL]                      │ │
│  └──────────────────────────────────────────────┘ │
│  Status: 3 active | 45.2 MB/s                    │
└──────────────────────────────────────────────────┘
```

**Add Download Sheet:** URL input, save path (with Browse button → NSOpenPanel), thread slider (1–32), optional schedule time picker.

**Settings Sheet:** Default thread count slider, default save path (with Browse), language picker, notification toggle.

**User Interactions per Status:**

| Status | Actions |
|---|---|
| downloading | Pause / Cancel |
| paused | Resume / Cancel |
| completed | Open folder / Delete |
| failed | Retry / Delete |
| canceled | Remove |
| scheduled | Cancel schedule / Edit time |

## New Features

- **Search:** `DownloadsViewModel.searchText` → `downloads.filter { $0.filename.localizedCaseInsensitiveContains(text) }`
- **Sort:** Sort picker (priority / added date / filename / status)
- **Notifications:** `UNUserNotificationCenter.requestAuthorization` on first launch; fire on completion/failure
- **Dock progress:** `NSApp.dockTile.badgeLabel = "3"` + custom `NSDockTile` view drawing progress bar
- **Tray:** `NSStatusBar.system.statusItem` with icon, menu (Show / separator / Quit); shows badge when downloading
- **Scheduled downloads:** `ScheduleService` persists to `schedules.json`, checks every 60s with `Timer`

## Persistence

| Data | Path |
|---|---|
| Settings | `~/Library/Application Support/com.dm.app/settings.json` |
| History | `~/.download-manager/history.json` |
| Pending recovery | `~/.download-manager/pending-downloads.json` |
| Schedules | `~/.download-manager/schedules.json` |

## i18n

Xcode String Catalog (`.xcstrings`) with zh-CN and en-US. All user-facing strings use `Text(verbatim:)` with localized string keys. SwiftUI `environment(\.locale)` handles runtime switching.

## Error Handling

- Network errors → retry chunk 1x after 1s delay, max 3 failures → mark task as `failed`
- Disk full / permission → immediate `failed` with error message
- App crash → `pending-downloads.json` restored on next launch
- Server doesn't support Range → fallback to single-thread stream mode
- Invalid URL → validation at input time, show inline error

## Testing Strategy

- **Unit:** DownloadManager logic (state transitions, retry logic, priority sorting), SpeedCalculator
- **Integration:** Mock URLProtocol for chunk download simulation
- **Manual:** Real HTTP downloads, pause/resume/cancel flow, schedule timing, notifications
