export const IPC_CHANNELS = {
  // Main -> Renderer
  DOWNLOAD_STATE_UPDATE: 'download-state:update',
  HISTORY_UPDATE: 'history:update',
  SETTINGS_UPDATE: 'settings:update',

  // Renderer -> Main (downloads)
  ADD_DOWNLOAD: 'download:add',
  PAUSE_DOWNLOAD: 'download:pause',
  RESUME_DOWNLOAD: 'download:resume',
  STOP_DOWNLOAD: 'download:stop',
  DELETE_ITEM: 'download:delete',
  RESTART_ITEM: 'download:restart',

  // Renderer -> Main (settings)
  GET_SETTINGS: 'settings:get',
  UPDATE_SETTINGS: 'settings:update',

  // History
  CLEAR_HISTORY: 'history:clear',

  // File browser dialog
  SHOW_OPEN_DIALOG: 'dialog:show-open-directory',
} as const;
