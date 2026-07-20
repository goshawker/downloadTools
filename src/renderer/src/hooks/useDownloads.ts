import { useState, useEffect } from 'react';
import type { DownloadItem } from '../../shared/types';

export function useDownloads() {
  const [downloads, setDownloads] = useState<DownloadItem[]>([]);

  useEffect(() => {
    if (!window.electronAPI) return;

    window.electronAPI.onDownloadStateUpdate((items: DownloadItem[]) => {
      setDownloads(items);
    });

    // Trigger initial load
    window.electronAPI.ready();

    return () => {
      window.electronAPI.removeDownloadStateListener();
    };
  }, []);

  const pause = (id: string) => window.electronAPI?.pauseDownload(id);
  const resume = (id: string) => window.electronAPI?.resumeDownload(id);
  const stop = (id: string) => window.electronAPI?.stopDownload(id);
  const remove = async (id: string) => {
    if (window.electronAPI) {
      await window.electronAPI.deleteItem(id);
    }
  };

  return { downloads, pause, resume, stop, remove };
}
