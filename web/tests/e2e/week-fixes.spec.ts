import { expect, test } from '@playwright/test';

// Cross platform bugs found in the redesign: the web Week screen disagreed with the iPhone and the board. The demo is the
// board's story (?seed=punch, test builds only): shifts on Nov 2, 3, 9 and 10, one stub for Nov 2 to Nov 15, today Nov 9.
test.beforeEach(async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-11-09T12:00:00'));
});

const week = (page: import('@playwright/test').Page) => page.goto('/?fake=1&seed=punch&device=available#/home');

test('Next payday is the payday, the day after the pay period ends', async ({ page }) => {
  await week(page);
  const line = page.locator('.punch-line', { hasText: 'Next payday' });
  await expect(line.locator('.mono')).toHaveText('Nov 16');
});

test('the hours on the card are the hours of the week you browse', async ({ page }) => {
  await week(page);
  const big = page.locator('.punch-big');
  await expect(big).toHaveText('17.5');
  await page.getByRole('button', { name: 'Previous week' }).click();
  await expect(page.locator('.punch-week')).toHaveText('Week of Nov 2');
  await expect(big).toHaveText('18');
  await page.getByRole('button', { name: 'Next week' }).click();
  await expect(big).toHaveText('17.5');
});

test('opened in December, Week shows the November shifts and their pay period', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-12-03T12:00:00'));
  await week(page);
  await expect(page.locator('.punch-week')).toHaveText('Week of Nov 9');
  await expect(page.locator('.punch-big')).toHaveText('17.5');
  await expect(page.locator('.punch-line', { hasText: 'Hours this pay period' }).locator('.mono')).toHaveText('35.5 h');
  await expect(page.locator('.list-row .row-name')).toHaveText(['Nov 9', 'Nov 10']);
});

test('the week list shows the oldest shift first', async ({ page }) => {
  await week(page);
  await expect(page.locator('.list-row .row-name')).toHaveText(['Nov 9', 'Nov 10']);
});

test('the note grows to its words on load: all of it shows', async ({ page }) => {
  await page.goto('/?fake=1&seed=hours&device=available&cloud=0#/payroll-note');
  await page.waitForSelector('[data-screen=S10]');
  await page.locator('main button:has-text("Write")').click();
  await page.waitForSelector('#payroll-subject');
  const body = page.locator('#payroll-body');
  const [clientHeight, scrollHeight] = await body.evaluate((el) => [el.clientHeight, el.scrollHeight]);
  expect(scrollHeight, `the note box is ${clientHeight} px tall for ${scrollHeight} px of words`).toBeLessThanOrEqual(clientHeight + 1);
});
