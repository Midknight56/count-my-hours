import { expect, test, type Page } from '@playwright/test';
import stubs from '../../../shared/fixtures/ai/f3_stubs.json' with { type: 'json' };
import rules from '../../../shared/fixtures/ai/f4_good.json' with { type: 'json' };
import { completeSetup } from './app-setup';
import { activity, button, enableCloud, enterRulePage, field, pasteStub, preview, script, shiftAnswer, words } from './judge-steps';
const noActivity = { jobs: 0, cloudCalls: 0 };

test.beforeEach(async ({ page }) => {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
});

test('a line without a time is refused', async ({ page }) => {
  const line = 'Worked a long shift';
  await button(page, 'Add a shift').click();
  await script(page, line, shiftAnswer('today', '17:00'));
  await field(page, 'Type a line about your shift').fill(line);
  await button(page, 'Read shift').click();
  await expect(words(page, 'Could not read that line. Pick the times by hand.')).toBeVisible();
  await expect(field(page, 'Start')).toHaveValue('');
  await expect(field(page, 'End')).toHaveValue('');
});

test('a gross value missing from the pasted stub stays blank', async ({ page }) => {
  const full = stubs.cases.find(row => row.name === 'full stub')!;
  const text = full.text.replace('\nGross pay $480.00', '');
  await script(page, text, full.answer);
  await pasteStub(page, text);
  await expect(field(page, 'Regular hours')).toHaveValue('32');
  await expect(field(page, 'Gross pay')).toHaveValue('');
});

async function savedShift(page: Page) {
  await button(page, 'Add a shift').click();
  await field(page, 'Date').fill('2026-11-02');
  await field(page, 'Start').fill('09:00');
  await field(page, 'End').fill('17:00');
  await button(page, 'Save').click();
  await expect(words(page, '9:00 AM to 5:00 PM')).toBeVisible();
  await button(page, 'Back').click();
}

test('offline without approval leaves the record intact and queues nothing', async ({ page, context }) => {
  await savedShift(page);
  await enableCloud(page);
  await enterRulePage(page);
  await expect(preview(page)).toBeVisible();
  await context.setOffline(true);
  await expect(preview(page).getByText('Offline', { exact: true })).toBeVisible();
  await preview(page).getByRole('button', { name: 'Not now', exact: true }).click();
  await expect(preview(page)).toBeHidden();
  await expect(page.getByText(/Saved until you are online\.|No rules found on this page\./)).toBeVisible();
  await expect.poll(() => activity(page)).toEqual(noActivity);
  await button(page, 'Back').click();
  await button(page, 'Record').click();
  await expect(page.getByText(/Nov 2.*9:00 AM.*5:00 PM/).first()).toBeVisible();
});

test('Not now sends nothing and queues nothing', async ({ page }) => {
  await enableCloud(page);
  await script(page, rules.text, rules.answer);
  await enterRulePage(page);
  const sheet = preview(page);
  await expect(sheet).toBeVisible();
  await sheet.getByRole('button', { name: 'Not now', exact: true }).click();
  await expect(sheet).toBeHidden();
  await expect(page.getByText(/Rules from your pages|No rules found on this page\./)).toBeVisible();
  await expect.poll(() => activity(page)).toEqual(noActivity);
});
