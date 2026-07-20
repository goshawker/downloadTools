import { app, BrowserWindow, ipcMain, Tray, Menu, nativeImage, clipboard, shell } from 'electron';
import * as path from 'path';
import * as os from 'os';
import * as fs from 'fs';
import { DownloadItem, HistoryRecord, AppSettings } from '../shared/types';
import { IPC_CHANNELS } from '../shared/ipc-channels';
import { DownloadManager } from './download/manager';

let mainWindow: BrowserWindow | null = null;
let tray: Tray | null = null;

function getSettingsPath(): string {
  return path.join(app.getPath('userData'), 'settings.json');
}

const defaultSettings: AppSettings = {
  defaultThreads: 8,
  defaultSavePath: path.join(os.homedir(), 'Downloads'),
  language: 'zh-CN',
};

function getSettings(): AppSettings {
  const settingsFile = getSettingsPath();
  try {
    if (fs.existsSync(settingsFile)) {
      return { ...defaultSettings, ...JSON.parse(fs.readFileSync(settingsFile, 'utf-8')) };
    }
  } catch {}
  return defaultSettings;
}

function saveSettings(settings: AppSettings): void {
  const settingsFile = getSettingsPath();
  fs.writeFileSync(settingsFile, JSON.stringify(settings, null, 2));
}

const manager = new DownloadManager({
  onStateUpdate(items) {
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send(IPC_CHANNELS.DOWNLOAD_STATE_UPDATE, items);
    }
  },
  onHistoryUpdate(history: HistoryRecord[]) {
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send(IPC_CHANNELS.HISTORY_UPDATE, history);
    }
  },
});

// Persist crash recovery data
manager.persistPendingDownloads();

function createWindow(): void {
  mainWindow = new BrowserWindow({
    width: 920,
    height: 680,
    minWidth: 700,
    minHeight: 500,
    titleBarStyle: 'hiddenInset',
    backgroundColor: '#1a1b2e',
    frame: true,
    webPreferences: {
      preload: path.join(__dirname, '../preload/preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });

  const isDev = process.env.NODE_ENV === 'development';
  if (isDev) {
    mainWindow.loadURL('http://localhost:5173');
    mainWindow.webContents.openDevTools({ mode: 'detach' });
  } else {
    mainWindow.loadFile(path.join(__dirname, '../../renderer/index.html'));
  }

  // Create tray icon
  const trayIcon = nativeImage.createEmpty();
  tray = new Tray(trayIcon);
  tray.setToolTip('Download Manager');
  const contextMenu = Menu.buildFromTemplate([
    { label: 'Show', click: () => mainWindow?.show() },
    { type: 'separator' },
    { label: 'Quit', click: () => app.quit() },
  ]);
  tray.setContextMenu(contextMenu);

  // IPC handlers for downloads
  ipcMain.handle(IPC_CHANNELS.ADD_DOWNLOAD, async (_event, data) => {
    const settings = getSettings();
    let filename = '';
    try {
      const urlObj = new URL(data.url);
      const pathname = urlObj.pathname;
      const lastSegment = pathname.split('/').filter(Boolean).pop() || 'download';
      filename = decodeURIComponent(lastSegment);
    } catch {
      filename = `download_${Date.now()}`;
    }

    const sanitizedFilename = filename.replace(/[/\\:*?"<>|]/g, '_');
    const savePath = data.savePath || settings.defaultSavePath;
    const threads = data.threads || settings.defaultThreads;
    const fullPath = path.join(savePath, sanitizedFilename);

    return manager.addItem({
      url: data.url,
      filename: sanitizedFilename,
      savePath: fullPath,
      threads,
    });
  });

  ipcMain.handle(IPC_CHANNELS.PAUSE_DOWNLOAD, (_event, id) => {
    manager.pauseItem(id);
  });

  ipcMain.handle(IPC_CHANNELS.RESUME_DOWNLOAD, (_event, id) => {
    manager.resumeItem(id);
  });

  ipcMain.handle(IPC_CHANNELS.STOP_DOWNLOAD, (_event, id) => {
    manager.stopItem(id);
  });

  ipcMain.handle(IPC_CHANNELS.DELETE_ITEM, (_event, id) => {
    return manager.deleteItem(id);
  });

  // IPC handler: file browser dialog for save path selection
  ipcMain.handle(IPC_CHANNELS.SHOW_OPEN_DIALOG, async () => {
    const result = await app.showOpenDialog(mainWindow!, {
      properties: ['openDirectory'],
    });
    if (!result.canceled && result.filePaths.length > 0) {
      return result.filePaths[0];
    }
    return null;
  });

  // Send initial state on ready
  ipcMain.on('ready', () => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send(IPC_CHANNELS.DOWNLOAD_STATE_UPDATE, manager.getItems());
      mainWindow.webContents.send(IPC_CHANNELS.HISTORY_UPDATE, manager.getHistory());
      const settings = getSettings();
      mainWindow.webContents.send(IPC_CHANNELS.SETTINGS_UPDATE, settings);
    }
  });

  // Handle clipboard paste for URL input
  ipcMain.on('paste-url', async () => {
    const text = clipboard.readText();
    if (text && mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send('clipboard-text', text);
    }
  });
}

app.whenReady().then(() => {
  createWindow();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) {
      createWindow();
    }
  });
});

// Persist pending downloads on exit/crash for recovery
app.on('before-quit', () => {
  manager.persistPendingDownloads();
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') {
    app.quit();
  }
});
