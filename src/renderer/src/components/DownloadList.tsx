import type { DownloadItem } from '../../shared/types';
import DownloadItemRow from './DownloadItem';

interface Props {
  items: DownloadItem[];
  onPause: (id: string) => void;
  onResume: (id: string) => void;
  onStop: (id: string) => void;
  onRemove: (id: string) => void;
}

export default function DownloadList({ items, onPause, onResume, onStop, onRemove }: Props) {
  if (items.length === 0) {
    return (
      <div className="empty-state">
        <svg width="64" height="64" viewBox="0 0 24 24" fill="none">
          <path d="M12 2L12 16M12 16L7 11M12 16L17 11M4 18H20" stroke="#6c5ce7" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"/>
        </svg>
        <h3>No downloads yet</h3>
        <p>Add a URL to start downloading</p>
      </div>
    );
  }

  return (
    <div className="download-list">
      {items.map(item => (
        <DownloadItemRow
          key={item.id}
          item={item}
          onPause={onPause}
          onResume={onResume}
          onStop={onStop}
          onRemove={onRemove}
        />
      ))}
    </div>
  );
}
