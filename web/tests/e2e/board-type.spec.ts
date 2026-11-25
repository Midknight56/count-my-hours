import { expect, test, type Locator, type Page } from '@playwright/test';

// The board draws times, hours and money in the number face, in the text colour, at body size (17 px). The demo is the
// board's story (?seed=punch, test builds only), today Nov 9.
test.use({ viewport: { width: 390, height: 844 } });
test.beforeEach(async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-11-09T12:00:00'));
});

const open = (page: Page, route: string) => page.goto(`/?fake=1&seed=punch&device=available#/${route}`);

/** How the words of an element are drawn: face, size, weight, and whether they have the text colour. */
const drawn = (el: Locator) => el.evaluate((node) => {
  const s = getComputedStyle(node);
  return { mono: /mono/i.test(s.fontFamily), size: Math.round(parseFloat(s.fontSize)), weight: Number(s.fontWeight), plain: s.color === getComputedStyle(document.body).color };
});

for (const scheme of ['light', 'dark'] as const) {
  test(`${scheme}: a shift's times on Week are numbers in the text colour`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await open(page, 'home');
    const times = page.getByText('9:00 AM to 6:00 PM', { exact: true }).first();
    await expect(times).toBeVisible();
    expect(await drawn(times)).toEqual({ mono: true, size: 17, weight: 500, plain: true });
  });

  test(`${scheme}: Verdict's week lines and pay table are drawn as the board draws them`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: scheme });
    await open(page, 'verdict');
    await page.waitForSelector('[data-screen=S9]');
    const week = page.locator('.list-row', { hasText: 'Week of Nov 2' });
    expect.soft(await drawn(week.locator('.row-name')), 'week name').toMatchObject({ size: 14, weight: 600 });
    expect.soft(await drawn(week.locator('.row-sub .mono').first()), 'week hours').toEqual({ mono: true, size: 17, weight: 500, plain: true });
    const regular = page.locator('.list-row', { hasText: 'Regular hours' }).filter({ hasNotText: 'Week of' });
    expect.soft(await drawn(regular.locator('.row-name')), 'table label').toMatchObject({ size: 17, weight: 400 });
    expect.soft(await drawn(regular.locator('.row-value')), 'table value').toEqual({ mono: true, size: 17, weight: 500, plain: true });
    const expected = page.locator('.list-row', { hasText: 'Expected gross pay' });
    expect.soft(await drawn(expected.getByText(/532\.50$/)), 'money').toEqual({ mono: true, size: 17, weight: 600, plain: true });
  });
}
