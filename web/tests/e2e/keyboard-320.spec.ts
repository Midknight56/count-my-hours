import { expect, test, type Locator, type Page } from '@playwright/test';

// A 320 x 568 phone with all text at 200% and the keyboard open (260 px, as the reach check: 308 left). On Add shift,
// Setup and Rules each text field with focus shows whole, with nothing on top of it, and the main button can be brought
// into view, whole and uncovered. On so short a screen no bar is pinned (Save scrolls with the page, so it covers no
// field).
const KEYBOARD = 260;

const bigText = (page: Page) => page.evaluate(() => {
  const els = [...document.querySelectorAll<HTMLElement>('body *')];
  const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
  els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
});

/** Where an element is, and what covers it: a point near each edge must give the element itself (or what is in it). */
const seen = (el: Locator) => el.evaluate((node) => {
  const r = node.getBoundingClientRect();
  const x = Math.min(innerWidth - 2, Math.max(1, r.left + r.width / 2));
  const covered = [r.top + 4, r.top + r.height / 2, r.bottom - 4].flatMap((y) => {
    const hit = document.elementFromPoint(x, y);
    return hit && (node === hit || node.contains(hit)) ? [] : [`${Math.round(y)}: ${hit ? hit.className || hit.tagName : 'off the screen'}`];
  });
  return { top: Math.round(r.top), bottom: Math.round(r.bottom), screen: innerHeight, covered };
});

const screens: { name: string; path: string; button: string; open?: (page: Page) => Promise<void> }[] = [
  { name: 'Add shift', path: '/?fake=1&seed=workspace&device=available#/add-shift', button: 'Save' },
  { name: 'Setup', path: '/?fake=1#/setup', button: 'Start' },
  { name: 'Rules', path: '/?fake=1&seed=workspace&device=available#/rules', button: 'Read page',
    open: (page) => page.getByRole('button', { name: 'Add an official page' }).click() },
];

for (const screen of screens) {
  test(`keyboard open at 320 x 568, 200% text: ${screen.name}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'phone');
    await page.setViewportSize({ width: 320, height: 568 });
    await page.goto(screen.path);
    await page.waitForSelector('main [data-screen]');
    await screen.open?.(page);
    await page.waitForTimeout(500);
    await bigText(page);
    await page.waitForTimeout(300);
    const fields = page.locator('main :is(textarea, input:not([type=checkbox], [type=radio], [type=file], [type=hidden])):visible');
    const count = await fields.count();
    expect(count, 'text fields').toBeGreaterThan(0);
    const faults: string[] = [];
    for (let i = 0; i < count; i++) {
      const field = fields.nth(i);
      await page.setViewportSize({ width: 320, height: 568 });
      await field.focus();
      await page.setViewportSize({ width: 320, height: 568 - KEYBOARD });
      await page.waitForTimeout(250);
      // The browser brings the field with focus into view, no further than it must.
      await field.evaluate((el) => el.scrollIntoView({ block: 'nearest' }));
      await page.waitForTimeout(250);
      const label = await field.evaluate((el) => (el as HTMLInputElement).labels?.[0]?.textContent?.trim() || el.id || el.tagName);
      const f = await seen(field);
      if (f.covered.length) faults.push(`field "${label}" ${f.top} to ${f.bottom} of ${f.screen}, covered at ${f.covered.join(', ')}`);
      if (i === 0) await page.screenshot({ path: `${process.env.SHOT_DIR ?? 'test-results/keyboard'}/${screen.name.replace(/\W+/g, '-')}.png` });
    }
    const button = page.getByRole('button', { name: screen.button, exact: true });
    await button.evaluate((el) => el.scrollIntoView({ block: 'nearest' }));
    await page.waitForTimeout(250);
    const b = await seen(button);
    if (b.covered.length) faults.push(`${screen.button} ${b.top} to ${b.bottom} of ${b.screen}, covered at ${b.covered.join(', ')}`);
    await page.screenshot({ path: `${process.env.SHOT_DIR ?? 'test-results/keyboard'}/${screen.name.replace(/\W+/g, '-')}-button.png` });
    expect(faults).toEqual([]);
  });
}
