import { contextBridge, ipcRenderer } from 'electron';
import { DownloadItem, HistoryRecord, AppSettings } from '../shared/types';
import type { ElectronAPI } from '../preload/index';

const api = {
  // Subscribe to events (main -> renderer)
  onDownloadStateUpdate: (callback: (items: DownloadItem[]) => void) => {
    ipcRenderer.on(IPC_CHANNELS.DOWNLOAD_STATE_UPDATE, (_event, items) => callback(items));
  },
  removeDownloadStateListener: () => {
    ipcRenderer.removeAllListeners(IPC_CHANNELS.DOWNLOAD_STATE_UPDATE);
  },

  onHistoryUpdate: (callback: (history: HistoryRecord[]) => void) => {
    ipcRenderer.on(IPC_CHANNELS.HISTORY_UPDATE, (_event, history) => callback(history));
  },
  removeHistoryListener: () => {
    ipcRenderer.removeAllListeners(IPC_CHANNELS.HISTORY_UPDATE);
  },

  onSettingsUpdate: (callback: (settings: AppSettings) => void) => {
    ipcRenderer.on(IPC_CHANNELS.SETTINGS_UPDATE, (_event, settings) => callback(settings));
  },
  removeSettingsListener: () => {
    ipcRenderer.removeAllListeners(IPC_CHANNELS.SETTINGS_UPDATE);
  },

  // Invoke commands (renderer -> main)
  addDownload: (data: { url: string; savePath?: string; threads?: number }) =>
    ipcRenderer.invoke(IPC_CHANNELS.ADD_DOWNLOAD, data),
  pauseDownload: (id: string) => ipcRenderer.invoke(IPC_CHANNELS.PAUSE_DOWNLOAD, id),
  resumeDownload: (id: string) => ipcRenderer.invoke(IPC_CHANNELS.RESUME_DOWNLOAD, id),
  stopDownload: (id: string) => ipcRenderer.invoke(IPC_CHANNELS.STOP_DOWNLOAD, id),
  deleteItem: (id: string) => ipcRenderer.invoke(IPC_CHANNELS.DELETE_ITEM, id),
  getSettings: () => ipcRenderer.invoke(IPC_CHANNELS.GET_SETTINGS),
  updateSettings: (settings: AppSettings) => ipcRenderer.invoke(IPC_CHANNELS.UPDATE_SETTINGS, settings),
  clearHistory: () => ipcRenderer.invoke(IPC_CHANNELS.CLEAR_HISTORY),

  // Open folder for completed downloads
  openDownloadFolder: (savePath: string) => {
    const dir = savePath.includes('.part') ? '' : savePath;
    ipcRenderer.send(IPC_CHANNELS.OPEN_DOWNLOAD_FOLDER, dir);
  },

  // Show file browser dialog
  showOpenDialog: () => ipcRenderer.invoke(IPC_CHANNELS.SHOW_OPEN_DIALOG),

  // Utility
  ready: () => ipcRenderer.send('ready'),
  pasteUrl: () => ipcRenderer.send('paste-url'),
  onClipboardText: (callback: (text: string) => void) => {
    ipcRenderer.on('clipboard-text', (_event, text) => callback(text));
  },
  removeClipboardListener: () => {
    ipcRenderer.removeAllListeners('clipboard-text');
  },

  // i18n helper — renderer can call main to get current language setting
};

contextBridge.exposeInMainWorld('electronAPI', api);

export type ElectronAPI = typeof api;
