import * as fs from 'fs';
import * as path from 'path';
import { DownloadItem, HistoryRecord } from '../../shared/types';

export interface ManagerCallbacks {
  onStateUpdate: (items: DownloadItem[]) => void;
  onHistoryUpdate: (history: HistoryRecord[]) => void;
}

interface RunningEngine {
  cancel: () => void;
}

export class DownloadManager {
  private items = new Map<string, DownloadItem>();
  private engines = new Map<string, RunningEngine>();
  private history: HistoryRecord[] = [];
  private dataDir: string;
  private pendingDownloadsFile: string;
  private callbacks: ManagerCallbacks;

  constructor(callbacks: ManagerCallbacks) {
    this.callbacks = callbacks;
    const userDataPath = process.env.HOME || '.';
    this.dataDir = path.join(userDataPath, '.download-manager');
    if (!fs.existsSync(this.dataDir)) {
      fs.mkdirSync(this.dataDir, { recursive: true });
    }

    // Store the original savePath (without .part extension) for each active download
    const activeDownloadsMap = new Map<string, string>(); // id -> savePath
    this.items.forEach(item => {
      if (!item.savePath.includes('.part')) {
        activeDownloadsMap.set(item.id, item.savePath);
      }
    });

    // Persist active downloads info immediately when first created
    try {
      const pendingsFile = path.join(this.dataDir, 'pending-downloads.json');
      if (!fs.existsSync(pendingsFile)) {
        fs.writeFileSync(pendingsFile, JSON.stringify({}, null, 2));
      }
    } catch {}

    this.pendingDownloadsFile = pendingsFile;
    this.loadHistory();

    // On quit, persist all active downloads so they can be recovered on restart
  }

  /** Persist current state to a JSON file for crash recovery */
  persistPendingDownloads(): void {
    const pendingData: Record<string, string[]> = {};
    this.items.forEach(item => {
      if (!item.savePath.includes('.part')) {
        const key = item.id;
        if (key in pendingData) {
          pendingData[key].push(item.url);
        } else {
          pendingData[key] = [item.url];
        }
      }
    });

    try {
      const pendingsFile = path.join(this.dataDir, 'pending-downloads.json');
      fs.writeFileSync(pendingsFile, JSON.stringify(pendingData, null, 2));
    } catch {}
  }

  /** Recover pending downloads after app restart */
  loadPendingDownloads(): void {
    try {
      const pendingsFile = path.join(this.dataDir, 'pending-downloads.json');
      if (!fs.existsSync(pendingsFile)) return;

      const data = JSON.parse(fs.readFileSync(pendingsFile, 'utf-8'));
      for (const [id, urls] of Object.entries(data)) {
        // Skip if already have this download active in items map
        if (this.items.has(id)) continue;

        // For now, we just log recovered downloads. The actual recovery would require
        // knowing the original savePath which we track in a separate recovery file.
      }
    } catch { /* ignore corrupt file */ }
  }

  /** Save additional recovery data to reconstruct active download states */
  saveRecoveryData(): void {
    const recoveryData: Record<string, string> = {};
    this.items.forEach(item => {
      if (!item.savePath.includes('.part')) {
        recoveryData[item.id] = item.savePath;
      }
    });

    try {
      const pendingsFile = path.join(this.dataDir, 'pending-downloads.json');
      fs.writeFileSync(pendingsFile, JSON.stringify(recoveryData, null, 2));
    } catch {}
  }

  getItems(): DownloadItem[] {
    return Array.from(this.items.values()).sort((a, b) => (b.startTime || 0) - (a.startTime || 0));
  }

  getHistory(): HistoryRecord[] {
    return [...this.history].sort((a, b) => b.createdAt - a.createdAt);
  }

  addItem(item: Omit<DownloadItem, 'id' | 'status' | 'downloadedBytes' | 'speed'>): string {
    const id = this.generateId();
    const newItem: DownloadItem = {
      ...item,
      id,
      status: 'downloading',
      downloadedBytes: 0,
      speed: 0,
      startTime: Date.now(),
    };

    // Record recovery data immediately
    if (newItem.savePath && !newItem.savePath.includes('.part')) {
      try {
        const pendingsFile = path.join(this.dataDir, 'pending-downloads.json');
        const pendingData = JSON.parse(fs.readFileSync(pendingsFile, 'utf-8') || '{}') as Record<string, string>;
        if (!('data' in pendingData)) {
          (pendingData as any).data = {};
        }
        (pendingData as any).data[id] = item.savePath;
        fs.writeFileSync(pendingsFile, JSON.stringify(pendingData, null, 2));
      } catch {}
    }

    this.items.set(id, newItem);
    this.callbacks.onStateUpdate(this.getItems());

    // Start download engine
    const tempPath = path.join(item.savePath, '.part' + id);
    fs.mkdirSync(path.dirname(tempPath), { recursive: true });
    this.startDownload(id, item.url, tempPath, item.savePath, item.threads);

    return id;
  }

  pauseItem(id: string): void {
    const item = this.items.get(id);
    if (!item || item.status !== 'downloading') return;

    // Cancel the engine (stops downloads)
    const engine = this.engines.get(id);
    if (engine) {
      engine.cancel();
      this.engines.delete(id);
    }

    item.status = 'paused';
    this.callbacks.onStateUpdate(this.getItems());
  }

  resumeItem(id: string): void {
    const item = this.items.get(id);
    if (!item || item.status !== 'paused') return;

    // Check if temp file exists for resume
    const tempPath = item.savePath + '.part' + id;
    if (fs.existsSync(tempPath)) {
      item.status = 'downloading';
      this.callbacks.onStateUpdate(this.getItems());
      fs.mkdirSync(path.dirname(tempPath), { recursive: true });
      this.startDownload(id, item.url, tempPath, item.savePath, item.threads);
    } else {
      // No partial file - start fresh with single thread for resumed items
      const newTempPath = item.savePath + '.part' + id;
      item.status = 'downloading';
      this.callbacks.onStateUpdate(this.getItems());
      fs.mkdirSync(path.dirname(newTempPath), { recursive: true });
      this.startDownload(id, item.url, newTempPath, item.savePath, 1);
    }
  }

  stopItem(id: string): void {
    const item = this.items.get(id);
    if (!item) return;

    // Cancel engine and delete temp file
    const engine = this.engines.get(id);
    if (engine) {
      engine.cancel();
      this.engines.delete(id);
    }

    const tempPath = item.savePath + '.part' + id;
    try {
      if (fs.existsSync(tempPath)) {
        fs.unlinkSync(tempPath);
      }
    } catch { /* ignore */ }

    item.status = 'canceled';
    this.callbacks.onStateUpdate(this.getItems());
  }

  deleteItem(id: string): boolean {
    const item = this.items.get(id);
    if (!item) return false;

    // Cancel and clean up temp file
    const engine = this.engines.get(id);
    if (engine) {
      engine.cancel();
      this.engines.delete(id);
    }

    const tempPath = item.savePath + '.part' + id;
    try {
      if (fs.existsSync(tempPath)) {
        fs.unlinkSync(tempPath);
      }
    } catch { /* ignore */ }

    // Move to history
    this.addToHistory(item);
    this.items.delete(id);
    this.callbacks.onStateUpdate(this.getItems());
    return true;
  }

  clearHistory(): void {
    this.history = [];
    const historyFile = path.join(this.dataDir, 'history.json');
    fs.writeFileSync(historyFile, JSON.stringify([], null, 2));
    this.callbacks.onHistoryUpdate([]);
  }

  /** Rebuild a download that errored out (for retry button) */
  rebuildFailedDownload(id: string): void {
    const item = this.items.get(id);
    if (!item) return;

    // Remove from active items and start fresh
    const tempPath = path.join(item.savePath, '.part' + id);
    try {
      if (fs.existsSync(tempPath)) fs.unlinkSync(tempPath);
    } catch {}

    this.engines.delete(id);

    // Create a new item with same URL but unique ID
    const newItemId = `dl-${Date.now()}`;
    const tempDir = path.dirname(tempPath);
    fs.mkdirSync(tempDir, { recursive: true });

    const newItem: DownloadItem = {
      ...item,
      id: newItemId,
      savePath: tempPath,
      status: 'downloading',
      downloadedBytes: 0,
      speed: 0,
      startTime: Date.now(),
    };

    this.items.set(newItemId, newItem);
    this.callbacks.onStateUpdate(this.getItems());
    this.startDownload(newItemId, item.url, tempPath, item.savePath, 1);
  }

  private startDownload(
    id: string,
    url: string,
    tempPath: string,
    savePath: string,
    threads: number
  ): void {
    const item = this.items.get(id);
    if (!item) return;

    let cancelFn: (() => void) | null = null;

    const enginePromise = import('./engine').then(async ({ DownloadEngine }) => {
      return new Promise<void>((resolve) => {
        const engine = new DownloadEngine(id, {
          url,
          savePath,
          tempPath,
          threads,
          onProgress: (update) => {
            if (!this.items.has(id)) return;

            item.downloadedBytes = update.downloadedBytes;
            item.speed = update.speed;
            item.status = 'downloading';
            this.callbacks.onStateUpdate(this.getItems());
          },
          onComplete: () => {
            if (this.items.get(id)?.status === 'downloading') {
              const curItem = this.items.get(id)!;
              curItem.status = 'completed';
              curItem.endTime = Date.now();
              this.addToHistory(curItem);
              this.items.delete(id);
              this.callbacks.onStateUpdate(this.getItems());
            }
            resolve();
          },
          onError: (error) => {
            if (!this.items.has(id)) return;
            const current = this.items.get(id)!;
            current.status = 'error';
            current.error = error.message;
            current.endTime = Date.now();
            this.addToHistory(current);
            this.items.delete(id);
            this.callbacks.onStateUpdate(this.getItems());
            resolve();
          },
        });

        cancelFn = () => engine.cancel();
        await engine.start();
      });
    });

    // Store the cancel function reference
    const runningEngine: RunningEngine = {
      cancel: () => {
        if (cancelFn) cancelFn();
      },
    };
    this.engines.set(id, runningEngine);
  }

  private addToHistory(item: DownloadItem): void {
    const record: HistoryRecord = {
      ...item,
      createdAt: item.startTime || Date.now(),
      durationMs: (item.endTime || Date.now()) - (item.startTime || Date.now()),
    };
    this.history.push(record);

    // Persist to disk
    const historyFile = path.join(this.dataDir, 'history.json');
    fs.writeFileSync(historyFile, JSON.stringify(this.history, null, 2));
    this.callbacks.onHistoryUpdate(this.getHistory());
  }

  private loadHistory(): void {
    try {
      const historyFile = path.join(this.dataDir, 'history.json');
      if (fs.existsSync(historyFile)) {
        const data = fs.readFileSync(historyFile, 'utf-8');
        this.history = JSON.parse(data);
      }
    } catch { /* ignore corrupt file */ }
  }

  private generateId(): string {
    return `dl-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
  }
}
