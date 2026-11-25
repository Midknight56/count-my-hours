// Seen on the live site with text at 200% (25 Nov 2026): on a 320 px phone the cloud model names were cut off to the side
// on More.
import { expect, test } from '@playwright/test';

test('at 320 px with large text the cloud model names show whole', async ({ page }, info) => {
  test.skip(info.project.name !== 'phone', 'Phone sizes are set here.');
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto('/?fake=1&seed=workspace#/more');
  const models = page.locator('.model-list');
  await expect(models).toBeVisible();
  await page.evaluate(() => {
    const els = [...document.querySelectorAll<HTMLElement>('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(300);
  // A name's own span has no size of its own in the styles, so it follows the list, as with a phone's large text.
  await models.evaluate((el) => {
    el.querySelectorAll<HTMLElement>('.whole-word').forEach((w) => w.style.removeProperty('font-size'));
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(200);
  const hidden = await models.evaluate((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    const card = el.closest('.card')!.getBoundingClientRect();
    return Math.max(el.scrollWidth - el.clientWidth, Math.round(range.getBoundingClientRect().right - card.right));
  });
  expect(hidden, 'px of the model names out of sight').toBeLessThanOrEqual(1);
  // And no name is broken in two.
  expect(await models.evaluate((el) => [...el.querySelectorAll('.whole-word')]
    .filter((w) => new Set([...w.getClientRects()].map((r) => Math.round(r.top))).size > 1).map((w) => w.textContent))).toEqual([]);
  await expect(models.locator('.whole-word')).not.toHaveCount(0);
});
