import { useState, useEffect } from 'react';
import Header from './components/Header';
import DownloadList from './components/DownloadList';
import HistoryPanel from './components/HistoryPanel';
import AddDownloadDialog from './components/AddDownloadDialog';
import SettingsModal from './components/SettingsModal';
import { useDownloads } from './hooks/useDownloads';
import { useHistory } from './hooks/useHistory';
import { useSettings } from './hooks/useSettings';
import type { DownloadItem, HistoryRecord, AppSettings } from '../../shared/types';

type Tab = 'downloads' | 'history';

export default function App() {
  const [tab, setTab] = useState<Tab>('downloads');
  const [showAddDialog, setShowAddDialog] = useState(false);
  const [showSettings, setShowSettings] = useState(false);
  const { downloads, pause, resume, stop, remove } = useDownloads();
  const { history } = useHistory();
  const { settings, updateSettings } = useSettings();

  return (
    <div className="app">
      <Header
        onAdd={() => setShowAddDialog(true)}
        onSettings={() => setShowSettings(true)}
      />

      <div className="tab-bar">
        <button
          className={`tab ${tab === 'downloads' ? 'active' : ''}`}
          onClick={() => setTab('downloads')}
        >
          {settings.language === 'zh-CN' ? '下载列表' : 'Downloads'}
          {downloads.length > 0 && (
            <span className="badge">{downloads.length}</span>
          )}
        </button>
        <button
          className={`tab ${tab === 'history' ? 'active' : ''}`}
          onClick={() => setTab('history')}
        >
          {settings.language === 'zh-CN' ? '历史记录' : 'History'}
          {history.length > 0 && (
            <span className="badge">{history.length}</span>
          )}
        </button>
      </div>

      <div className="content">
        {tab === 'downloads' ? (
          <DownloadList
            items={downloads}
            onPause={pause}
            onResume={resume}
            onStop={stop}
            onRemove={remove}
          />
        ) : (
          <HistoryPanel
            history={history}
            onUpdateSettings={updateSettings}
          />
        )}
      </div>

      {showAddDialog && (
        <AddDownloadDialog
          onClose={() => setShowAddDialog(false)}
          settings={settings}
        />
      )}

      {showSettings && (
        <SettingsModal
          settings={settings}
          onSave={(newSettings) => {
            updateSettings(newSettings);
            setShowSettings(false);
          }}
          onClose={() => setShowSettings(false)}
        />
      )}
    </div>
  );
}
