import { useState } from 'react';
import type { AppSettings } from '../../shared/types';

interface Props {
  settings: AppSettings;
  onSave: (s: AppSettings) => void;
  onClose: () => void;
}

export default function SettingsModal({ settings, onSave, onClose }: Props) {
  const [threads, setThreads] = useState(String(settings.defaultThreads));
  const [savePath, setSavePath] = useState(settings.defaultSavePath);
  const [language, setLanguage] = useState(settings.language);
  const [showBrowse, setShowBrowse] = useState(false);

  const handleSave = () => {
    onSave({ defaultThreads: parseInt(threads, 10) || 8, defaultSavePath: savePath.trim() || settings.defaultSavePath, language });
    onClose();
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

  return (
    <div className="modal-overlay" onClick={onClose}>
      <div className="modal modal-settings" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <h2>Settings</h2>
          <button className="btn-close" onClick={onClose}>&times;</button>
        </div>
        <div className="modal-body">
          <div className="form-group">
            <label>Default Save Path</label>
            <div className="input-row">
              <input type="text" className="input browse-path-input" value={savePath} onChange={(e) => setSavePath(e.target.value)} />
              <button className="btn-browse" onClick={handleBrowse}>Browse</button>
            </div>
          </div>
          <div className="form-group">
            <label>Default Threads ({threads})</label>
            <input type="range" min="1" max="32" value={threads} onChange={(e) => setThreads(e.target.value)} className="slider" />
            <div className="slider-labels"><span>1</span><span>{threads}</span><span>32</span></div>
          </div>
          <div className="form-group">
            <label>Language / 语言</label>
            <select className="input" value={language} onChange={(e) => setLanguage(e.target.value)}>
              <option value="zh-CN">中文 (Chinese)</option>
              <option value="en-US">English</option>
            </select>
          </div>
          <div className="form-actions">
            <button className="btn-secondary" onClick={onClose}>Cancel</button>
            <button className="btn-primary" onClick={handleSave}>Save</button>
          </div>
        </div>
      </div>
    </div>
  );
}
