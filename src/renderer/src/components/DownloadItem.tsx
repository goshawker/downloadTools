import { useState } from 'react';
import type { DownloadItem } from '../../shared/types';

interface Props {
  item: DownloadItem;
  onPause: (id: string) => void;
  onResume: (id: string) => void;
  onStop: (id: string) => void;
  onRemove: (id: string) => void;
}

function formatBytes(bytes: number): string {
  if (bytes === 0) return '0 B';
  const k = 1024;
  const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
  const i = Math.floor(Math.log(bytes) / Math.log(k));
  return parseFloat((bytes / Math.pow(k, i)).toFixed(1)) + ' ' + sizes[i];
}

function formatSpeed(speed: number): string {
  if (speed === 0 && item.totalBytes > 0) {
    // For small files or just started downloads, still show progress as 0/s
    return formatBytes(speed) + '/s';
  }
  if (speed === 0) return '--';
  return formatBytes(speed) + '/s';
}

function formatDuration(ms: number): string {
  if (ms <= 0) return '--';
  const seconds = Math.floor(ms / 1000);
  const minutes = Math.floor(seconds / 60);
  const hours = Math.floor(minutes / 60);
  if (hours > 0) return `${hours}h ${minutes % 60}m`;
  if (minutes > 0) return `${minutes}m ${seconds % 60}s`;
  return `${seconds}s`;
}

function getStatusLabel(status: string, lang?: 'zh-CN' | 'en-US'): string {
  const map = {
    downloading: { zh: '下载中', en: 'Downloading' },
    paused: { zh: '已暂停', en: 'Paused' },
    completed: { zh: '已完成', en: 'Completed' },
    error: { zh: '错误', en: 'Error' },
    canceled: { zh: '已取消', en: 'Canceled' },
  };
  const labels = map[status as keyof typeof map] || { zh: status, en: status };
  return (lang || 'zh-CN') === 'zh-CN' ? labels.zh : labels.en;
}

function getStatusColor(status: string): string {
  switch (status) {
    case 'downloading': return '#74b9ff';
    case 'paused': return '#ffeaa7';
    case 'completed': return '#55efc4';
    case 'error': return '#ff7675';
    case 'canceled': return '#b2bec3';
    default: return '#dfe6e9';
  }
}

export default function DownloadItem({ item, onPause, onResume, onStop, onRemove }: Props) {
  const [showDetails, setShowDetails] = useState(false);
  const lang = 'zh-CN'; // Can be passed from parent for i18n integration later

  const progress = item.totalBytes > 0 ? (item.downloadedBytes / item.totalBytes) * 100 : 0;

  // Open folder for completed downloads via preload API instead of calling delete
  const handleOpenFolder = () => {
    if (window.electronAPI && item.status === 'completed') {
      window.electronAPI.openDownloadFolder(item.savePath);
    } else if (item.status === 'downloading' || item.status === 'paused') {
      // Open the Downloads folder where it will be saved
      if (window.electronAPI) {
        const settings = (window.electronAPI as any).getSettings;
        // For now, just open in default download location
        window.open(item.savePath.replace('.part', ''));
      } else {
        window.open(item.savePath);
      }
    }
  };

  return (
    <div className={`download-item ${item.status}`}>
      <div className="item-header">
        <div className="item-icon" style={{ backgroundColor: getStatusColor(item.status) + '20' }}>
          <svg width="16" height="16" viewBox="0 0 24 24" fill="none">
            <path d="M13 2H6C5.46957 2 4.96086 2.21071 4.58579 2.58579C4.21071 2.96086 4 3.46957 4 4V20C4 20.5304 4.21071 21.0391 4.58579 21.4142C4.96086 21.7893 5.46957 22 6 22H18C18.5304 22 19.0391 21.7893 19.4142 21.4142C19.7893 21.0391 20 20.5304 20 20V9L13 2Z" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
            <path d="M13 2V9H20" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
          </svg>
        </div>
        <div className="item-info">
          <div className="item-name" title={item.filename}>{item.filename}</div>
          {showDetails && (
            <div className="item-url" title={item.url}>
              {item.url}
            </div>
          )}
        </div>
        <button
          className="btn-details"
          onClick={() => setShowDetails(!showDetails)}
          title={showDetails ? 'Hide details' : 'Show details'}
        >
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none">
            <path d={showDetails ? "M6 9L12 15L18 9" : "M6 15L12 9L18 15"} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
          </svg>
        </button>
      </div>

      <div className="item-progress">
        <div className="progress-bar">
          <div
            className="progress-fill"
            style={{ width: `${Math.min(progress, 100)}%` }}
          />
        </div>
        <div className="progress-info">
          <span className="progress-text">{formatBytes(item.downloadedBytes)} / {formatBytes(item.totalBytes)}</span>
          <span className={`status-badge status-${item.status}`}>
            {getStatusLabel(item.status, lang)}
          </span>
        </div>
      </div>

      <div className="item-footer">
        <div className="item-stats">
          <span className="stat">{formatSpeed(item.speed)}</span>
          {item.totalBytes > 0 && (
            <span className="stat">{progress.toFixed(1)}%</span>
          )}
          {item.status === 'completed' && item.startTime && (
            <span className="stat">
              {formatDuration((item.endTime || Date.now()) - item.startTime)}
            </span>
          )}
        </div>

        <div className="item-actions">
          {item.status === 'downloading' && (
            <button className="btn-action btn-pause" onClick={() => onPause(item.id)} title="Pause">
              <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor">
                <rect x="6" y="4" width="4" height="16" rx="1"/>
                <rect x="14" y="4" width="4" height="16" rx="1"/>
              </svg>
            </button>
          )}
          {item.status === 'paused' && (
            <button className="btn-action btn-resume" onClick={() => onResume(item.id)} title="Resume">
              <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor">
                <path d="M8 5V19L19 12L8 5Z"/>
              </svg>
            </button>
          )}
          {(item.status === 'downloading' || item.status === 'paused') && (
            <button className="btn-action btn-stop" onClick={() => onStop(item.id)} title="Stop">
              <svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor">
                <rect x="6" y="6" width="12" height="12" rx="1"/>
              </svg>
            </button>
          )}
          {item.status === 'completed' && (
            <>
              {/* "Open Folder" button - opens folder location */}
              <button className="btn-action btn-open" onClick={handleOpenFolder} title="Open in folder">
                <svg width="14" height="14" viewBox="0 0 24 24" fill="none">
                  <path d="M18 13V19C18 20.1046 17.1046 21 16 21H5C3.89543 21 3 20.1046 3 19V8C3 6.89543 3.89543 6 5 6H10" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/>
                  <path d="M15 3H21V9" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
                  <path d="M10 14L21 3" stroke="currentColor" strokeWidth="2" strokeLinecap="round"/>
                </svg>
              </button>
            </>
          )}
          {item.status === 'error' && (
            <button className="btn-action btn-retry" onClick={() => {
              // Retry: restart download as new item with same URL and filename
              if (window.electronAPI) {
                const id = window.electronAPI.addDownload({ url: item.url, savePath: '', threads: 1 });
              }
            }} title="Retry">
              <svg width="14" height="14" viewBox="0 0 24 24" fill="none">
                <path d="M1 4V10H7" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
                <path d="M3.51 15C4.1964 16.8348 5.35733 18.4576 6.86265 19.7047C8.36797 20.9517 10.1503 21.7748 12.0448 22.0745C13.9394 22.3742 15.8633 22.1397 17.6283 21.3944C19.3933 20.649 20.928 19.4209 22.115 17.8456L23 16.5" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
                <path d="M23 16.5H16.5C15.3954 16.5 14.5 15.6046 14.5 14.5V8C14.5 6.89543 15.3954 6 16.5 6H22" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
              </svg>
            </button>
          )}
          <button className="btn-action btn-delete" onClick={() => onRemove(item.id)} title="Delete">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none">
              <path d="M3 6H5H21" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
              <path d="M8 6V4C8 3.46957 8.21071 2.96086 8.58579 2.58579C8.96086 2.21071 9.46957 2 10 2H14C14.5304 2 15.0391 2.21071 15.4142 2.58579C15.7893 2.96086 16 3.46957 16 4V6M19 6V20C19 20.5304 18.7893 21.0391 18.4142 21.4142C18.0391 21.7893 17.5304 22 17 22H7C6.46957 22 5.96086 21.7893 5.58579 21.4142C5.21071 21.0391 5 20.5304 5 20V6H19Z" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
            </svg>
          </button>
        </div>
      </div>

      {item.error && (
        <div className="item-error">{item.error}</div>
      )}
    </div>
  );
}
