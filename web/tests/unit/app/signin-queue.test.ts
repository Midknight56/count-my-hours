import { afterEach, expect, it, vi } from 'vitest';
import type { Job } from '@kit';
import { boot, openGate, stop } from './boot';

let core: Awaited<ReturnType<typeof boot>>;
afterEach(async () => {
  await stop(core);
  vi.useRealTimers();
  vi.resetModules();
});

async function enqueueRuleRead(signInDelay?: number) {
  core = await boot('', { seedWorkspace: true });
  await core.saveConsent({ sync_on: false });
  await openGate(core);
  const { app } = core;
  vi.useFakeTimers();
  let user: { uid: string } | null = null;
  let signedInAt: number | undefined;
  const signInQuietly = vi.fn(() => new Promise<'signed_in'>((resolve) => {
    if (signInDelay === undefined) return;
    setTimeout(() => {
      user = { uid: 'reader' };
      signedInAt = Date.now();
      resolve('signed_in');
    }, signInDelay);
  }));
  app.fb = { kit: { currentUser: () => user, signInQuietly } } as never;
  const history: Job[] = [];
  app.hybrid.jobs.subscribe((jobs) => history.push(...jobs));
  app.demo!.scripts.push({ match: '', steps: [{ text: '{"cards":[]}', source: 'cloud' }] });
  const job = await app.hybrid.queue.enqueue('f4_rules', 'f4_rules',
    { text: 'Overtime is paid after 40 hours.', source: 'Example', workspace: app.repo.snap().workspace!.id },
    { private: true, bytes: 32, approved: true });
  return { app, job, history, signedInAt: () => signedInAt, signInQuietly };
}

it('answers a waiting Rules job within three seconds of quiet sign in', async () => {
  const { app, history, signedInAt } = await enqueueRuleRead(12_000);
  await vi.advanceTimersByTimeAsync(8_001);
  expect(history).toContainEqual(expect.objectContaining({ status: 'waiting', lastError: 'offline', attempts: 0 }));
  expect(app.demo!.calls).toHaveLength(0);
  await vi.advanceTimersByTimeAsync(7_000);
  const done = history.find((row) => row.status === 'done');
  expect(done).toMatchObject({ attempts: 0, result: 0 });
  expect(done!.updatedAt - signedInAt()!).toBeGreaterThanOrEqual(0);
  expect(done!.updatedAt - signedInAt()!).toBeLessThanOrEqual(3_000);
  expect(app.demo!.calls).toHaveLength(1);
});

it('keeps a Rules job waiting without attempts when quiet sign in hangs', async () => {
  const { app, job, history, signInQuietly } = await enqueueRuleRead();
  await vi.advanceTimersByTimeAsync(8_001);
  expect(history).toContainEqual(expect.objectContaining({ status: 'waiting', lastError: 'offline', attempts: 0 }));
  await vi.advanceTimersByTimeAsync(70_000);
  const waits = history.filter((row) => row.status === 'waiting' && row.lastError === 'offline');
  expect(waits.length).toBeGreaterThan(1);
  for (const row of waits) expect(row).toMatchObject({ attempts: 0, nextTryAt: null, claimedBy: null });
  expect(history.every((row) => ['waiting', 'running'].includes(row.status) && row.attempts === 0)).toBe(true);
  expect(await app.hybrid.jobs.get(job.id)).toMatchObject({ lastError: 'offline', attempts: 0 });
  expect(await app.hybrid.queue.status()).toMatchObject({ failed: 0, blocked: 0 });
  expect(app.demo!.calls).toHaveLength(0);
  expect(signInQuietly).toHaveBeenCalledOnce();
});
