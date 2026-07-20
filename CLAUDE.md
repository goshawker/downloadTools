# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

A macOS desktop download manager built with Electron + React + TypeScript. The app supports multi-threaded HTTP downloads with resume capability, download history, system tray integration, and i18n (zh-CN/en-US).

## Commands

```bash
npm install              # Install dependencies (no node_modules committed)
npm run dev              # Development: concurrently runs tsc --watch + Vite dev server (HMR on :5173)
npm run build            # Production build of both renderer and main process
npm start                # Launch the built app via Electron
npm run package          # Build + produce macOS DMG installer (electron-builder, output in release/)
```

## Architecture

**Three-layer IPC model:** Main process ↔ Preload bridge ↔ Renderer.

- `src/main/` — Electron main process. `index.ts` wires up BrowserWindow, tray icon, and all IPC handlers. Download orchestration lives in `download/manager.ts`.
- `src/preload/index.ts` — Exposes `window.electronAPI` via `contextBridge`. All renderer↔main communication flows through this typed API surface. Never import main-process modules directly from the renderer.
- `src/renderer/` — React app built with Vite. Entry at `src/renderer/src/main.tsx`, root component `App.tsx`.
- `src/shared/` — Types (`types.ts`) and IPC channel constants (`ipc-channels.ts`). Shared between main, preload, and renderer. Import via the `@shared/*` path alias.

**Data flow:** Main process is the source of truth for downloads and history. State changes push updates to the renderer via IPC events (e.g., `download-state:update`, `history:update`). Renderer-side hooks (`useDownloads`, `useHistory`, `useSettings`) subscribe to these events and keep React state in sync.

**Download engine:** `src/main/download/engine.ts` implements chunked HTTP downloads using `http`/`https` modules with Range requests. It plans chunks, downloads them with a thread pool, supports resume from `.part` temp files, and recycles chunks when threads free up (recursive `downloadAllChunks`).

**Persistence:**
- Settings → `<userData>/settings.json` (set in `src/main/index.ts`)
- History → `~/.download-manager/history.json` (set in `DownloadManager` constructor)

## Key Patterns

- **Adding a new feature:** Define the IPC channel in `src/shared/ipc-channels.ts`, handler in `src/main/index.ts`, API method in `src/preload/index.ts`, then create or extend a hook in `src/renderer/src/hooks/`.
- **Type safety:** Keep shared types in `src/shared/types.ts`. The preload script should export the typed API shape; renderer uses it via the global `Window.electronAPI` declaration.
- **i18n:** Language strings live in `src/shared/i18n/{zh-CN,en-US}.json`. Currently settings carry a `language` field but i18n runtime integration is not yet wired into components — update both JSON files when adding new strings.

## Known Issues

### Build Breaking
- `src/renderer/src/styles.css` is imported in `main.tsx:5` but does not exist. All UI components use className references but no CSS is defined. **Must create empty styles.css or remove the import before building.**

### Critical Gaps (Feature Incomplete)
- **File browser missing:** AddDownloadDialog and SettingsModal have "Browse" buttons with no `onClick` handlers. Should call `dialog.showOpenDialog` via preload to let users pick folders. Preload needs a new IPC channel for this.
- **i18n not integrated:** Translation keys in `src/shared/i18n/` are defined but never consumed by components. All text is hardcoded English (with two Chinese checks in Header.tsx). Need an i18n runtime or component-level translation helpers.
- **Crash recovery missing:** DownloadManager only tracks active downloads in memory. If the app crashes, all in-progress downloads are lost (history.json only stores completed/canceled items). Need to persist pending download state.

### Bugs
- **"Open Folder" action calls delete:** Completed downloads' button invokes `onRemove` instead of opening the file location via `shell.openPath()`.
- **No fallback for unknown Content-Length:** Engine rejects downloads when server doesn't send content-length or content-range headers, even if the resource is streamable. Should degrade to single-threaded streaming mode.

### Minor
- Search input in Header.tsx has no filtering logic bound.
- Speed calculation uses 0.5s threshold — small files may show `--` forever.
- `electron-store` dependency declared but unused; settings use manual fs writes.
