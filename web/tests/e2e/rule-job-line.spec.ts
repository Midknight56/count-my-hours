import { test, expect } from '@playwright/test';

// A rule page job that waits while there is signal is waiting for the cloud (a busy or slow model), not for signal:
// the line says "Waiting for the cloud." and keeps "Saved until you are online." for when there is no signal. Before,
// the offline words showed while Online, for minutes, on the live site.
async function waitingRuleJob(page: import('@playwright/test').Page) {
  return page.evaluate(async () => {
    const h = (window as any).__shell.hybrid;
    h.queue.stop();
    const ws = (window as any).__shell.repo.snap().workspace;
    const j = await h.queue.enqueue('f4_rules', 'f4_rules', { text: 'Overtime after 40 hours.', source: 'Labor office', workspace: ws.id },
      { private: true, bytes: 1, approved: true });
    await h.jobs.update(j.id, { status: 'waiting', lastError: 'server_busy', nextTryAt: Date.now() + 60_000 });
    return j.id as string;
  });
}

test('a waiting rule page job says Waiting for the cloud while online, and Saved until you are online with no signal', async ({ page, context }) => {
  await page.goto('/?fake=1&seed=workspace#/rules');
  await expect(page.locator('[data-screen="S12"]')).toBeVisible();
  await waitingRuleJob(page);
  const line = page.locator('[data-screen="S12"] [role="status"]');
  await expect(line).toHaveText('Waiting for the cloud.');
  await context.setOffline(true);
  await expect(line).toHaveText('Saved until you are online.');
  await context.setOffline(false);
  await expect(line).toHaveText('Waiting for the cloud.');
});
