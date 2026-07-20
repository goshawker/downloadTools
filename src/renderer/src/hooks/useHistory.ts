import { useState, useEffect } from 'react';
import type { HistoryRecord } from '../../shared/types';

export function useHistory() {
  const [history, setHistory] = useState<HistoryRecord[]>([]);

  useEffect(() => {
    if (!window.electronAPI) return;

    window.electronAPI.onHistoryUpdate((records: HistoryRecord[]) => {
      setHistory(records);
    });

    // Trigger initial load
    window.electronAPI.ready();

    return () => {
      window.electronAPI.removeHistoryListener();
    };
  }, []);

  const clearAll = async () => {
    if (window.electronAPI) {
      await window.electronAPI.clearHistory();
    }
  };

  return { history, clearAll };
}
