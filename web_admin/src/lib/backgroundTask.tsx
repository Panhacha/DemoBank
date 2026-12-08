import React, { createContext, useContext, useState } from 'react';

export interface BackgroundUploadStatus {
  status: 'idle' | 'uploading' | 'done' | 'error';
  fileName?: string;
  sizeMb?: string;
  message?: string;
}

interface BackgroundTaskContextValue {
  apkUpload: BackgroundUploadStatus;
  setApkUpload: React.Dispatch<React.SetStateAction<BackgroundUploadStatus>>;
}

const BackgroundTaskContext = createContext<BackgroundTaskContextValue | undefined>(undefined);

export function BackgroundTaskProvider({ children }: { children: React.ReactNode }) {
  const [apkUpload, setApkUpload] = useState<BackgroundUploadStatus>({ status: 'idle' });
  return (
    <BackgroundTaskContext.Provider value={{ apkUpload, setApkUpload }}>
      {children}
    </BackgroundTaskContext.Provider>
  );
}

export function useBackgroundTask() {
  const ctx = useContext(BackgroundTaskContext);
  if (!ctx) {
    throw new Error('useBackgroundTask must be used inside BackgroundTaskProvider');
  }
  return ctx;
}

