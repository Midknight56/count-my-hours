import { expect, test } from '@playwright/test';

// The board draws Week's two buttons side by side at 390 px, each label whole on one line.
test.beforeEach(async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-11-09T12:00:00'));
});

test('Read a schedule and Check a pay stub share a row, each on one line, at 390 px', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto('/?fake=1&seed=punch&device=available#/home');
  const buttons = page.locator('.btn-pair > .btn');
  await expect(buttons).toHaveCount(2);
  await page.evaluate(() => document.fonts.ready);
  const drawn = await buttons.evaluateAll((els) => els.map((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    const lines = new Set([...range.getClientRects()].filter((r) => r.width > 1).map((r) => Math.round(r.top / 8))).size;
    const box = el.getBoundingClientRect();
    return { words: el.textContent!.trim(), top: Math.round(box.top), width: Math.round(box.width), lines };
  }));
  expect(drawn[0]!.top, JSON.stringify(drawn)).toBe(drawn[1]!.top);
  expect(drawn.map((d) => d.lines), JSON.stringify(drawn)).toEqual([1, 1]);
});
