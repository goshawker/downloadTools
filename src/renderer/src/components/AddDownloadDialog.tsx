import { useState } from 'react';
import type { AppSettings } from '../../shared/types';

interface Props {
  onClose: () => void;
  settings: AppSettings;
}

export default function AddDownloadDialog({ onClose, settings }: Props) {
  const [url, setUrl] = useState('');
  const [savePath, setSavePath] = useState(settings.defaultSavePath);
  const [threads, setThreads] = useState(String(settings.defaultThreads));
  const [error, setError] = useState('');
  const [showBrowse, setShowBrowse] = useState(false);

  const handleAdd = async () => {
    if (!url.trim()) { setError('Please enter a URL'); return; }
    try { new URL(url); } catch { setError('Invalid URL format. Include http:// or https://'); return; }
    const tc = parseInt(threads, 10) || settings.defaultThreads;
    if (tc < 1 || tc > 32) { setError('Thread count must be between 1 and 32'); return; }
    try {
      await window.electronAPI.addDownload({ url: url.trim(), savePath: savePath.trim() || settings.defaultSavePath, threads: tc });
      onClose();
    } catch { setError('Failed to add download.'); }
  };

  const handleBrowse = async () => {
    try {
      setShowBrowse(true);
      const selectedPath = await window.electronAPI.showOpenDialog();
      if (selectedPath) {
        setSavePath(selectedPath);
      }
    } catch { /* user cancelled */ }
  };

  // Allow Enter key to trigger Browse in the save path input
  const handleKeyDownForBrowse = (e: React.KeyboardEvent) => {
    // If focused on the save path input, pressing Ctrl+Shift+B could be Browse shortcut
    if ((e.ctrlKey || e.metaKey) && e.key === 'B') {
      handleBrowse();
      e.preventDefault();
    }
  };

  return (
    <div className="modal-overlay" onClick={onClose}>
      <div className="modal modal-sm" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <h2>Add Download</h2>
          <button className="btn-close" onClick={onClose}>&times;</button>
        </div>
        <div className="modal-body">
          {error && <div className="modal-error">{error}</div>}
          <div className="form-group">
            <label>URL</label>
            <input type="text" className={`input ${error ? 'input-error' : ''}`} placeholder="https://example.com/file.zip" value={url} onChange={(e) => { setUrl(e.target.value); setError(''); }} onKeyDown={handleKeyDown} autoFocus />
          </div>
          <div className="form-group">
            <label>Save Path</label>
            <div className="input-row">
              <input type="text" className="input browse-path-input" value={savePath} onChange={(e) => setSavePath(e.target.value)} placeholder="/Users/.../Downloads" onKeyDown={handleKeyDownForBrowse} />
              <button className="btn-browse" onClick={handleBrowse}>Browse</button>
            </div>
          </div>
          <div className="form-group">
            <label>Threads ({threads})</label>
            <input type="range" min="1" max="32" value={threads} onChange={(e) => setThreads(e.target.value)} className="slider" />
            <div className="slider-labels"><span>1</span><span>{threads}</span><span>32</span></div>
          </div>
          <div className="form-actions">
            <button className="btn-secondary" onClick={onClose}>Cancel</button>
            <button className="btn-primary" onClick={handleAdd}>Start Download</button>
          </div>
        </div>
      </div>
    </div>
  );
}
