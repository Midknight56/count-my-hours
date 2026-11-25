// At 200% text the chosen value of every drop down list reads whole. A native list never wraps: at 320 px "Pick a
// country" ran under the kit's arrow. A list too narrow for its value shows the value in full under it, at the person's
// own text size (the text is not shrunk). Every screen with a list is walked, with every choice of a short list and the longest of a long one.
import { expect, test, type Page } from '@playwright/test';

const money = ['pay-currency', 'pay-period', 'week-start', 'work-rounding'];
const screens: Array<{ name: string; ids: string[]; open: (page: Page) => Promise<void> }> = [
  { name: 'what goes up', ids: ['up-country'], open: async (page) => { await page.goto('/?fake=1&seed=workspace#/up?ask=1'); } },
  { name: 'setup', ids: [...money, 'work-rule'], open: async (page) => { await page.goto('/?fake=1#/setup'); } },
  // The person's own overtime rule adds a list. The rule list goes last: its other choice takes that list away.
  { name: 'setup with own overtime rule', ids: [...money, 'rule-kind', 'work-rule'], open: async (page) => {
    await page.goto('/?fake=1#/setup');
    await page.locator('#work-rule').selectOption('custom');
  } },
];

/** Each element's own text size doubled, as Android's largest text does to px sizes (as reach-320). */
async function largest(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll('body *')] as HTMLElement[];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
    window.dispatchEvent(new Event('resize'));
  });
  await page.waitForTimeout(250);
}

/** Each drop down on screen whose chosen words show whole nowhere: not in its box and not under it. */
const unread = (page: Page) => page.locator('select').evaluateAll((all) => (all as HTMLSelectElement[]).flatMap((el) => {
  if (!el.getClientRects().length) return [];
  const words = el.selectedOptions[0]?.text.trim() ?? '';
  const cs = getComputedStyle(el);
  const ctx = document.createElement('canvas').getContext('2d')!;
  ctx.font = `${cs.fontWeight} ${cs.fontSize} ${cs.fontFamily}`;
  const room = el.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight);
  if (ctx.measureText(words).width <= room + 1) return [];
  const under = el.closest('.select-wrap')?.querySelector('[data-select-whole]') as HTMLElement | null;
  if (under && under.textContent === words && under.getClientRects().length && under.scrollWidth <= under.clientWidth + 1
    && under.getBoundingClientRect().right <= document.documentElement.clientWidth + 1) return [];
  return [`#${el.id} "${words}": ${Math.round(ctx.measureText(words).width)} px in ${Math.round(room)}`];
}));

/** Each arrow stays inside its list's own box when the line under it shows. */
const strayArrows = (page: Page) => page.locator('.select-wrap').evaluateAll((all) => all.flatMap((wrap) => {
  const select = wrap.querySelector('select')!;
  if (!select.getClientRects().length) return [];
  const box = select.getBoundingClientRect();
  const arrow = wrap.querySelector('.icon')!.getBoundingClientRect();
  return arrow.top >= box.top - 1 && arrow.bottom <= box.bottom + 1 ? [] : [select.id];
}));

for (const width of [320, 390]) {
  for (const screen of screens) {
    test(`every list reads whole at ${width} px: ${screen.name}`, async ({ page }) => {
      await page.setViewportSize({ width, height: 700 });
      await screen.open(page);
      await expect(page.locator('select:visible')).toHaveCount(screen.ids.length);
      await largest(page);
      expect(await unread(page)).toEqual([]);
      expect(await strayArrows(page)).toEqual([]);
      for (const id of screen.ids) {
        const list = page.locator(`#${id}`);
        const values = await list.evaluate((el: HTMLSelectElement) => {
          const all = [...el.options];
          if (all.length <= 12) return all.map((row) => row.value);
          return [all.reduce((best, row) => (row.text.trim().length > best.text.trim().length ? row : best)).value];
        });
        for (const value of values) {
          await list.selectOption(value);
          await page.waitForTimeout(100);
          expect(await unread(page)).toEqual([]);
          expect(await strayArrows(page)).toEqual([]);
        }
      }
      // The picture starts fresh: the same address would keep the last choice.
      await page.goto('about:blank');
      await screen.open(page);
      await expect(page.locator('select:visible')).toHaveCount(screen.ids.length);
      await largest(page);
      await page.locator('select:visible').last().evaluate((el) => el.scrollIntoView({ block: 'center' }));
      await page.screenshot({ path: `test-results/select-whole/${test.info().project.name}-${width}-${screen.name.replaceAll(' ', '-')}.png` });
    });
  }
}

test('a list that fits shows its words once', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 700 });
  await page.goto('/?fake=1&seed=workspace#/up?ask=1');
  await expect(page.getByRole('combobox').first()).toBeVisible();
  await expect(page.locator('[data-select-whole]')).toHaveCount(0);
});
