// A schedule read on a phone gave the right times and no dates: the columns read "Mon 11/30" and "Tue 12/1".
import { expect, test } from '@playwright/test';
import shared from '../../../shared/fixtures/logic/schedule_dates.json' with { type: 'json' };
import { completeSetup } from './app-setup';

const picture = '../android/app/src/test/resources/pixel/schedule_week_of_nov_30.png';

test('each read day carries its date, and a day with none says so', async ({ page }) => {
  await page.clock.setFixedTime(new Date(shared.table.today + 'T12:00:00Z'));
  // Set up by hand: the seeded workspace raises its own "changed on another device" sheet when the name is saved.
  await page.goto('/?fake=1&device=available&cloud=0#/setup');
  await completeSetup(page);
  await page.evaluate(() => { location.hash = '#/schedule-photo'; });
  const screen = page.locator('[data-screen="S6"]');
  await expect(screen.getByLabel('My name as written')).toBeVisible();
  const days = [...shared.table.answer.days, { day: 'Wed', start: '08:00', end: '16:00' }];
  await page.evaluate((answer) => {
    (window as any).__shell.demo.scripts.push({ match: '', steps: [{ text: JSON.stringify(answer) }] });
  }, { days });
  await screen.getByLabel('My name as written').fill('Alex');
  await screen.locator('input[type="file"]').setInputFiles(picture);
  await screen.getByRole('button', { name: 'Read my row', exact: true }).click();
  const cards = screen.locator('form.card');
  await expect(cards).toHaveCount(3);
  for (const [index, date] of shared.table.dates.entries()) {
    await expect(cards.nth(index).getByLabel('Date', { exact: true })).toHaveValue(date);
    await expect(cards.nth(index).getByText('Type a real date')).toHaveCount(0);
  }
  const blank = cards.nth(2);
  await expect(blank.getByLabel('Date', { exact: true })).toHaveValue('');
  await expect(blank.getByText('Type a real date')).toBeVisible();
  await blank.getByLabel('Date', { exact: true }).fill('2026-12-02');
  await expect(blank.getByText('Type a real date')).toHaveCount(0);
});
