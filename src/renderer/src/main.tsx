import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import '../styles.css';

// Type declaration for our preload API
declare global {
  interface Window {
    electronAPI: {
      onDownloadStateUpdate: (callback: (items: any[]) => void) => void;
      removeDownloadStateListener: () => void;
      onHistoryUpdate: (callback: (history: any[]) => void) => void;
      removeHistoryListener: () => void;
      onSettingsUpdate: (callback: (settings: any) => void) => void;
      removeSettingsListener: () => void;
      addDownload: (data: { url: string; savePath?: string; threads?: number }) => Promise<string>;
      pauseDownload: (id: string) => void;
      resumeDownload: (id: string) => void;
      stopDownload: (id: string) => void;
      deleteItem: (id: string) => boolean;
      getSettings: () => Promise<any>;
      updateSettings: (settings: any) => any;
      clearHistory: () => void;
      ready: () => void;
      pasteUrl: () => void;
      onClipboardText: (callback: (text: string) => void) => void;
      removeClipboardListener: () => void;
    };
  }
}

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
