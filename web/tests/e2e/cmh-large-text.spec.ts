import { expect, test, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';

// Every screen of layout.routes.json, and What goes up, at 320 px with all text at 200%: no word split across two lines,
// no text cut or off the screen, no sideways scroll. A word of 14 or more characters (a model name) may wrap, never cut.
test.use({ viewport: { width: 320, height: 640 } });

type Step = { click?: string; eval?: string; waitFor?: string };
type Route = { name: string; path: string; steps?: Step[]; waitFor?: string };
const cfg: { routes: Route[]; waitFor: string } = JSON.parse(readFileSync(new URL('../../../layout.routes.json', import.meta.url), 'utf8'));

async function faults(page: Page) {
  await page.evaluate(() => {
    const els = [...document.querySelectorAll<HTMLElement>('body *')];
    const sizes = els.map((el) => parseFloat(getComputedStyle(el).fontSize));
    els.forEach((el, i) => { if (sizes[i]) el.style.setProperty('font-size', `${sizes[i]! * 2}px`, 'important'); });
  });
  await page.evaluate(() => document.fonts?.ready);
  await page.waitForTimeout(200);
  return page.evaluate(() => {
    const out: string[] = [];
    const width = document.documentElement.clientWidth;
    if (document.documentElement.scrollWidth > width + 1) out.push(`the page scrolls sideways: ${document.documentElement.scrollWidth} px`);
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode() as Text | null; node; node = walker.nextNode() as Text | null) {
      const el = node.parentElement!;
      if (!node.data.trim() || el.closest('pre, textarea, option, select, script, style, [hidden], .sr-only')) continue;
      const style = getComputedStyle(el);
      if (style.visibility === 'hidden' || !el.getClientRects().length || el.getBoundingClientRect().width <= 1) continue;
      for (const match of node.data.matchAll(/\S+/g)) {
        const range = document.createRange();
        range.setStart(node, match.index); range.setEnd(node, match.index + match[0].length);
        const rects = [...range.getClientRects()].filter((r) => r.width > 0);
        if (!rects.length) continue;
        if (match[0].length < 14 && new Set(rects.map((r) => Math.round(r.top))).size > 1) out.push(`split word "${match[0]}"`);
        // Cut: past the screen, or past an ancestor that hides what overflows it (a sideways scroller is allowed).
        for (let box: HTMLElement | null = el; box; box = box.parentElement) {
          const s = getComputedStyle(box);
          if (s.overflowX === 'auto' || s.overflowX === 'scroll') break;
          const clips = s.overflowX === 'hidden' || s.overflowX === 'clip';
          const edge = box === document.body || box === document.documentElement ? { left: 0, right: width } : clips ? box.getBoundingClientRect() : null;
          if (edge && rects.some((r) => r.right > edge.right + 1 || r.left < edge.left - 1)) { out.push(`cut text "${match[0]}"`); break; }
        }
      }
    }
    // A heading never splits a word, however long: its text steps down instead.
    for (const heading of document.querySelectorAll('h1, h2, .head-title')) {
      if (!heading.getClientRects().length || getComputedStyle(heading).visibility === 'hidden') continue;
      const walk = document.createTreeWalker(heading, NodeFilter.SHOW_TEXT);
      for (let node = walk.nextNode() as Text | null; node; node = walk.nextNode() as Text | null) {
        for (const match of node.data.matchAll(/\S+/g)) {
          const range = document.createRange();
          range.setStart(node, match.index); range.setEnd(node, match.index + match[0].length);
          if (new Set([...range.getClientRects()].filter((r) => r.width > 0).map((r) => Math.round(r.top))).size > 1) out.push(`split heading "${match[0]}"`);
        }
      }
    }
    return [...new Set(out)];
  });
}

for (const route of cfg.routes) {
  test(`320 px, 200% text: ${route.name}`, async ({ page }) => {
    await page.goto(route.path);
    await page.waitForSelector(route.waitFor ?? cfg.waitFor);
    for (const step of route.steps ?? []) {
      if (step.click) await page.locator(step.click).first().click();
      else if (step.eval) await page.evaluate(step.eval);
      else if (step.waitFor) await page.waitForSelector(step.waitFor);
    }
    await page.waitForTimeout(300);
    expect(await faults(page)).toEqual([]);
  });
}

const sheetOf = (page: Page) => page.getByRole('dialog');

/** A cloud send up to the payload: Cloud help on, age and country answered. */
async function reachPayload(page: Page) {
  const sheet = page.getByRole('dialog', { name: 'What goes up' });
  const send = sheet.getByRole('button', { name: 'Send', exact: true });
  const on = sheet.getByRole('button', { name: 'Cloud help', exact: true });
  const country = sheet.getByLabel('Where do you live?');
  await expect(on.or(send).or(country).first()).toBeVisible();
  if (await on.count()) await on.click();
  await expect(send.or(country).first()).toBeVisible();
  if (await country.count()) {
    await sheet.getByRole('button', { name: 'Yes', exact: true }).click();
    await country.selectOption('US');
    await sheet.getByRole('button', { name: 'Continue', exact: true }).click();
  }
  await expect(send).toBeVisible();
  return sheet;
}

async function readRules(page: Page, words: string) {
  await page.goto('/?fake=1&seed=workspace&device=unavailable#/rules');
  await page.getByRole('button', { name: 'Add an official page', exact: true }).click();
  await page.getByLabel('Source', { exact: true }).fill('State page');
  await page.getByLabel('Page text', { exact: true }).fill(words);
  await page.getByRole('button', { name: 'Read page', exact: true }).click();
  return reachPayload(page);
}

test('320 px, 200% text: What goes up for a rules page, nothing hidden to the side, no Do not ask again', async ({ page }) => {
  const sheet = await readRules(page, 'See https://www.example.gov/labour/standards/overtime-pay-for-hours-over-forty-in-a-work-week for the rule.');
  await expect(sheet.getByText(/gemini/).first()).toBeVisible();
  await expect(sheet.getByText('Do not ask again for this kind of text')).toHaveCount(0);
  expect(await faults(page)).toEqual([]);
  const hidden = await sheet.locator('[data-payload]').evaluate((el) => el.scrollWidth - el.clientWidth);
  expect(hidden, 'payload px hidden to the side').toBeLessThanOrEqual(1);
});

// Every sheet (a panel over the screen) too: the layout list holds screens only.
const sheets: Array<{ name: string; path: string; open?: (page: Page) => Promise<void> }> = [
  ...['workspace', 'account', 'delete', 'copy', 'restore', 'older'].map((name) => ({ name, path: `/?fake=1&seed=workspace#/more?sheet=${name}` })),
  { name: 'sync', path: '/?fake=1&seed=workspace#/more', open: async (page) => {
    const sync = page.getByRole('switch', { name: 'Sync my data' });
    if (await sync.isChecked()) await sync.click();
    await expect(sync).not.toBeChecked();
    await sync.click();
  } },
  { name: 'model help', path: '/?fake=1&seed=workspace&device=no_api#/model', open: async (page) => {
    await page.getByRole('button', { name: 'How to turn it on', exact: true }).click();
  } },
  { name: 'delete a shift', path: '/?fake=1&seed=hours&device=available#/shift', open: async (page) => {
    await page.getByRole('button', { name: 'Delete', exact: true }).click();
  } },
];

for (const sheet of sheets) {
  test(`320 px, 200% text: the ${sheet.name} sheet`, async ({ page }) => {
    await page.goto(sheet.path);
    await page.waitForSelector('main [data-screen]');
    await sheet.open?.(page);
    await expect(sheetOf(page)).toBeVisible();
    await page.waitForTimeout(300);
    expect(await faults(page)).toEqual([]);
  });
}

for (const size of [{ name: '390', width: 390, height: 844, big: false }, { name: '320 at 200%', width: 320, height: 640, big: true }]) {
  test(`${size.name}: a sheet title sits 12 px under the header row`, async ({ page }) => {
    await page.setViewportSize({ width: size.width, height: size.height });
    await page.goto('/?fake=1&seed=workspace#/more?sheet=workspace');
    await expect(sheetOf(page)).toBeVisible();
    if (size.big) await faults(page);
    await page.waitForTimeout(300);
    const gap = await sheetOf(page).evaluate((el) => {
      const title = el.querySelector('.sheet-head h2')!.getBoundingClientRect();
      const above = [...el.querySelectorAll('.sheet-row button, .sheet-row .chip')].map((node) => node.getBoundingClientRect()).filter((r) => r.height > 0);
      return Math.min(...above.map((r) => title.top - r.bottom));
    });
    expect(gap).toBeGreaterThanOrEqual(11.5);
  });
}

test('the workspace name sheet says why Save is off, and the line can be scrolled into view at 200%', async ({ page }) => {
  await page.goto('/?fake=1&seed=workspace#/more?sheet=workspace');
  const dialog = page.getByRole('dialog', { name: 'Workspace details' });
  await expect(dialog).toBeVisible();
  await expect(dialog.getByText('Enter a workspace name.')).toHaveCount(0);
  await dialog.getByLabel('Workspace name').fill('');
  await expect(dialog.getByRole('button', { name: 'Save', exact: true })).toBeDisabled();
  const reason = dialog.getByText('Enter a workspace name.');
  await expect(reason).toBeVisible();
  await faults(page);
  await reason.scrollIntoViewIfNeeded();
  const [box, body] = [await reason.boundingBox(), await dialog.locator('.sheet-body').boundingBox()];
  expect(box!.y + box!.height).toBeLessThanOrEqual(Math.min(640, body!.y + body!.height) + 1);
});
