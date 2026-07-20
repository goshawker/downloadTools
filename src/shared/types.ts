export type DownloadStatus = 'idle' | 'downloading' | 'paused' | 'completed' | 'error' | 'canceled';

export interface DownloadItem {
  id: string;
  url: string;
  filename: string;
  savePath: string;
  totalBytes: number;
  downloadedBytes: number;
  speed: number; // bytes per second
  status: DownloadStatus;
  threads: number;
  startTime?: number;
  endTime?: number;
  error?: string;
}

export interface HistoryRecord extends DownloadItem {
  createdAt: number;
  durationMs: number;
}

export type Language = 'zh-CN' | 'en-US';

export interface AppSettings {
  defaultThreads: number;
  defaultSavePath: string;
  language: Language;
}
