import type { HistoryRecord } from '../../shared/types';
import DownloadItemRow from './DownloadItem';

interface Props {
  history: HistoryRecord[];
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

function formatBytes(bytes: number): string {
  if (bytes === 0) return '0 B';
  const k = 1024;
  const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
  const i = Math.floor(Math.log(bytes) / Math.log(k));
  return parseFloat((bytes / Math.pow(k, i)).toFixed(1)) + ' ' + sizes[i];
}

export default function HistoryPanel({ history }: Props) {
  if (history.length === 0) {
    return (
      <div className="empty-state">
        <svg width="64" height="64" viewBox="0 0 24 24" fill="none">
          <circle cx="12" cy="12" r="9" stroke="#6c5ce7" strokeWidth="2"/>
          <path d="M12 8V13" stroke="#6c5ce7" strokeWidth="2" strokeLinecap="round"/>
          <path d="M12 17H12.01" stroke="#6c5ce7" strokeWidth="2" strokeLinecap="round"/>
        </svg>
        <h3>No history yet</h3>
        <p>Completed and canceled downloads will appear here</p>
      </div>
    );
  }

  return (
    <div className="download-list">
      {history.map(item => (
        <DownloadItemRow
          key={`${item.id}-${item.createdAt}`}
          item={item}
          onPause={() => {}}
          onResume={() => {}}
          onStop={() => {}}
          onRemove={() => {}}
        />
      ))}
    </div>
  );
}
