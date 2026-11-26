import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';
import { activity, button, enableCloud, field, preview, script, shiftAnswer, words } from './judge-steps';

test('Read shift asks before using the cloud when the browser has no model', async ({ page }) => {
  const line = '2026-11-02: Started at 09:00 and finished at 17:30';
  await page.goto('/?fake=1&device=no_api#/setup');
  await completeSetup(page);
  await enableCloud(page);
  await script(page, line, shiftAnswer('2026-11-02', '17:30'));
  await button(page, 'Add a shift').click();
  await field(page, 'Type a line about your shift').fill(line);
  await button(page, 'Read shift').click();

  const sheet = preview(page);
  await expect(sheet).toBeVisible();
  await expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
  await expect(page.locator('[data-state="model-missing"]')).toHaveCount(0);
  await sheet.getByRole('button', { name: 'Send', exact: true }).click();
  await expect(sheet).toBeHidden();
  await expect(field(page, 'Start')).toHaveValue('09:00');
  await expect(field(page, 'End')).toHaveValue('17:30');
  await expect.poll(() => activity(page)).toEqual({ jobs: 0, cloudCalls: 1 });
  await expect(words(page, 'In the cloud')).toBeVisible();
});
