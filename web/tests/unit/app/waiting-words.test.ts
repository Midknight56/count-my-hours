// @vitest-environment happy-dom
import { h, render } from 'preact';
import { act } from 'preact/test-utils';
import { afterEach, beforeEach, expect, it } from 'vitest';
import type { Job } from '@kit';
import { app, set, start } from '../../../src/app/core';
import { Rules } from '../../../src/screens/S12Rules';
import { Ledger } from '../../../src/screens/S22Ledger';
import { WaitCard } from '../../../src/ui/modelCard';

const root = document.createElement('main');

beforeEach(async () => {
  history.replaceState(null, '', '/?fake=1');
  await start();
  const now = Date.now();
  const job: Job = {
    id: 'waiting-job', kind: 'f4_rules', feature: 'f4_rules', status: 'waiting',
    attempts: 0, modelIndex: 0, quotaHits: 0, nextTryAt: null, claimedBy: null, claimUntil: null,
    deviceId: app.state.prefs.device_id, payload: null, payloadRef: null, bytes: 0,
    lastError: 'offline', result: null, createdAt: now, updatedAt: now,
  };
  set({ jobs: [job] });
});

afterEach(async () => {
  await act(() => render(null, root));
  app.hybrid.queue.stop();
});

const ledgerRow = () => root.querySelector('[data-job="waiting"]')?.textContent;

it.each([
  [false, 'none', 'Waiting for signal'],
  [true, 'none', 'Still waiting for sign in.'],
  [true, 'anonymous', 'Waiting for the cloud.'],
] as const)('shows the waiting row when online is %s and the app account is %s', async (online, account, words) => {
  set({ online, account });
  await act(() => render(h(Ledger, {}), root));
  expect(ledgerRow()).toContain(words);
  if (online) expect(ledgerRow()).not.toContain('Waiting for signal');
});

it('updates the ledger when quiet Firebase sign in finishes, then when signal goes away', async () => {
  let reportUser: (user: { uid: string } | null) => void = () => {};
  app.fb = { kit: { auth: {
    currentUser: null,
    onAuthStateChanged(cb: typeof reportUser) { reportUser = cb; return () => {}; },
  } } } as never;
  await act(() => render(h(Ledger, {}), root));
  expect(ledgerRow()).toContain('Still waiting for sign in.');
  await act(() => reportUser({ uid: 'reader' }));
  expect(app.state.account).toBe('none');
  expect(ledgerRow()).toContain('Waiting for the cloud.');
  await act(() => set({ online: false }));
  expect(ledgerRow()).toContain('Waiting for signal');
});

it('shows signal and sign-in waits on the Rules screen', async () => {
  await act(() => render(h(Rules, {}), root));
  expect(root.querySelector('[role=status]')?.textContent).toBe('Still waiting for sign in.');
  await act(() => set({ online: false }));
  expect(root.textContent).toContain('Waiting for signal');
  expect(root.querySelector('[role=status]')?.textContent).toBe('Saved until you are online.');
});

it('shows sign-in wait on the cloud card and keeps the retry time for a signed-in user', async () => {
  await act(() => render(h(WaitCard, { next: Date.now(), saved: true }), root));
  expect(root.textContent).toBe('Still waiting for sign in.');
  await act(() => set({ account: 'anonymous' }));
  expect(root.textContent).toContain('Waiting for the cloud. Saved. Next try ');
});
