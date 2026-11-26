import { useEffect, useState } from 'preact/hooks';
import type { Job } from '@kit';
import { app, type AppState } from '../app/core';

export function useHasCloudUser(account: AppState['account']): boolean {
  const auth = app.fb?.kit.auth;
  const [hasUser, setHasUser] = useState(() => Boolean(auth?.currentUser));
  useEffect(() => auth?.onAuthStateChanged((user) => setHasUser(Boolean(user))), [auth]);
  return auth ? hasUser : account !== 'none';
}

export function waitMessageKey(online: boolean, hasUser: boolean, lastError: Job['lastError'] = null) {
  if (!online) return 'wait.signal';
  if (!hasUser && (lastError === null || lastError === 'offline')) return 'wait.sign_in';
  if (lastError === 'offline') return 'wait.cloud_pending';
}
