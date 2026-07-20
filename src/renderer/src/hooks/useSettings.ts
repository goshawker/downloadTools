import { useState, useEffect } from 'react';
import type { AppSettings } from '../../shared/types';

export function useSettings() {
  const [settings, setSettings] = useState<AppSettings>({
    defaultThreads: 8,
    defaultSavePath: '',
    language: 'zh-CN',
  });

  useEffect(() => {
    if (!window.electronAPI) return;

    window.electronAPI.onSettingsUpdate((newSettings: AppSettings) => {
      setSettings(newSettings);
    });

    // Load initial settings
    window.electronAPI.getSettings().then(setSettings);
    window.electronAPI.ready();

    return () => {
      window.electronAPI.removeSettingsListener();
    };
  }, []);

  const updateSettings = (newSettings: Partial<AppSettings>) => {
    if (window.electronAPI) {
      window.electronAPI.updateSettings({ ...settings, ...newSettings });
    }
  };

  return { settings, updateSettings };
}
