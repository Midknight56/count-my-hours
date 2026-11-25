import { expect, test } from '@playwright/test';
import rules from '../../../shared/fixtures/ai/f4_good.json' with { type: 'json' };
import { completeSetup } from './app-setup';
import { enableCloud, enterRulePage, preview, script } from './judge-steps';

// Cards at a normal phone size: two cards never touch, a source label is only as wide as its words, and a quoted line
// is drawn as a quote.
test.use({ viewport: { width: 390, height: 844 } });

test('Verdict: the week card and the pay table stand 12 px apart', async ({ page }) => {
  await page.clock.setFixedTime(new Date('2026-11-09T12:00:00'));
  await page.goto('/?fake=1&seed=punch&device=available#/verdict');
  await page.waitForSelector('[data-screen=S9] .pay-rows .list-card');
  const gap = await page.evaluate(() => document.querySelector('.pay-rows .list-card')!.getBoundingClientRect().top
    - document.querySelector('.week-rows .list-card')!.getBoundingClientRect().bottom);
  expect(gap).toBeGreaterThanOrEqual(11.5);
});

test('a rule card: the source label fits its words and the page line is drawn as a quote', async ({ page }) => {
  await page.goto('/?fake=1&device=available#/setup');
  await completeSetup(page);
  await enableCloud(page, false);
  await page.getByRole('button', { name: 'Week', exact: true }).click();
  await script(page, rules.text, rules.answer);
  await enterRulePage(page);
  await preview(page).getByRole('button', { name: 'Send', exact: true }).click();
  const card = page.getByRole('article').filter({ hasText: rules.expected[0]!.quote });
  const chip = card.getByText('In the cloud', { exact: true }).locator('xpath=ancestor-or-self::*[contains(@class,"chip")][1]');
  await expect(chip).toBeVisible();
  const wide = await card.evaluate((el) => el.getBoundingClientRect().width);
  expect((await chip.boundingBox())!.width).toBeLessThan(wide * 0.6);
  const quote = await card.locator('blockquote').evaluate((el) => {
    const s = getComputedStyle(el);
    return { left: parseFloat(s.marginLeft), line: parseFloat(s.borderLeftWidth) };
  });
  expect(quote).toEqual({ left: 0, line: 4 });
});
