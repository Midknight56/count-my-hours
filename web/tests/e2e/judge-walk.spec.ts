import { expect, test, type Locator, type Page, type TestInfo } from '@playwright/test';
import { fileURLToPath } from 'node:url';
import rules from '../../../shared/fixtures/ai/f4_good.json' with { type: 'json' };
import strings from '../../../shared/tables/strings.domain.en.json' with { type: 'json' };
import { completeSetup } from './app-setup';
import { activity, button, enableCloud, enterRulePage, field, pasteStub, preview, readShiftLine, saveReadShift, script, shiftAnswer, words } from './judge-steps';

const stub = 'Start 2026-11-02\nEnd 2026-11-15\nRegular 32.00\nOvertime 0.00\nRate $15.00\nGross pay $480.00';
/** UPDATE_JUDGE_SHOTS=1 (the kit picture maker): the walk saves its screens to docs/screens/judge, at full sharpness. */
const forPictures = process.env.UPDATE_JUDGE_SHOTS === '1';
// The contest pictures read a real official page (docs/sources/SOURCES.md, copied word for word); the checks use the
// shared fixture.
const official = 'For covered, nonexempt employees, the Fair Labor Standards Act (FLSA) requires overtime pay at a rate of not less than one and one-half times an employee\'s regular rate of pay after 40 hours of work in a workweek.';
const officialQuote = 'after 40 hours of work in a workweek';
const rulePage = forPictures
  ? { text: official, source: 'U.S. Department of Labor', quote: officialQuote, heading: 'Overtime', answer: { cards: [{ topic: 'overtime', quote: officialQuote }] } }
  : { text: rules.text, source: 'Example source', quote: rules.expected[0]!.quote, heading: 'Pay stub', answer: rules.answer };
// The verdict shows its line as three sentences, each on its own line (the redesign's board).
const gapFacts = ['Paid 32 h.', 'You logged 35.5 h.', '$52.50 short.'];
const heading = (page: Page, name: string) => page.getByRole('heading', { name, exact: true });

async function picture(page: Page, info: TestInfo, step: number | string, target: Locator, top?: Locator) {
  await target.scrollIntoViewIfNeeded();
  // A contest picture shows the top half of the screen large: what it is about stands just under the header.
  if (forPictures) {
    // Room below the page lets the last card of a screen reach the top too; it is taken away after the picture.
    if (top) await top.evaluate((el) => {
      document.body.style.paddingBottom = '100vh';
      (el.closest('.card') ?? el).scrollIntoView({ block: 'start' });
      window.scrollBy(0, -((document.querySelector('.topbar')?.getBoundingClientRect().height ?? 0) + 12));
    });
    else await page.evaluate(() => window.scrollTo(0, 0));
  }
  const name = String(step).padStart(2, '0');
  await page.screenshot({
    path: fileURLToPath(new URL(`../../../docs/screens/${forPictures ? 'judge' : info.project.name}/${name}.png`, import.meta.url)),
    scale: forPictures ? 'device' : 'css',
  });
  if (forPictures) await page.evaluate(() => { document.body.style.paddingBottom = ''; });
}

test('a judge can read shifts and a stub offline, then read rules and draft a note in the cloud', async ({ page, context }, info) => {
  await page.setViewportSize(info.project.name === 'phone' ? { width: 390, height: 844 } : { width: 1280, height: 800 });
  await page.clock.setFixedTime(new Date('2026-11-16T12:00:00Z'));
  // The headless browser has no share sheet; a phone has one. The contest pictures draw Share as a phone does.
  if (forPictures) await page.addInitScript(() => { Object.defineProperty(navigator, 'share', { value: async () => {} }); });
  await page.goto('/?fake=1&device=available');

  await test.step('1. Tour', async () => {
    await expect(heading(page, 'Your hours, kept by you.')).toBeVisible();
    await button(page, 'Next').click();
    await expect(heading(page, 'Check your pay stub.')).toBeVisible();
    await button(page, 'Next').click();
    const screen = heading(page, 'Works with no signal.');
    await expect(screen).toBeVisible();
    await picture(page, info, 1, screen);
  });

  await test.step('2. Set up your hours', async () => {
    await button(page, 'Start').click();
    await expect(heading(page, 'Set up your hours')).toBeVisible();
    await field(page, 'Currency').selectOption('USD');
    await field(page, 'Your name').fill('Alex');
    await field(page, 'Employer name').fill('Payroll');
    await completeSetup(page);
    await picture(page, info, 2, heading(page, 'Week'));
  });

  await test.step('Check the device model is ready', async () => {
    await button(page, 'More').click();
    await button(page, 'On device model').click();
    await expect(words(page, 'Ready. Works with no signal.')).toBeVisible();
    await button(page, 'Back').click();
    await button(page, 'Week').click();
  });

  await test.step('3. Read and save one shift with the device model', async () => {
    await context.setOffline(true);
    await expect(words(page, 'Offline')).toBeVisible();
    const line = '2026-11-02: Started at 09:00 and finished at 17:30';
    await script(page, line, shiftAnswer('2026-11-02', '17:30'));
    await readShiftLine(page, line, '2026-11-02', '17:30', 'On this device');
    // The picture shows the line from its start, so the date reads whole.
    await field(page, 'Type a line about your shift').evaluate((e: HTMLInputElement) => { e.setSelectionRange(0, 0); e.scrollLeft = 0; e.blur(); });
    await picture(page, info, 3, field(page, 'Unpaid break'), words(page, 'Type a line about your shift'));
    await saveReadShift(page, '9:00 AM to 5:30 PM');
  });

  await test.step('4. Read and save three shifts by rules, then check the Ledger', async () => {
    for (const date of ['2026-11-03', '2026-11-09', '2026-11-10']) {
      await readShiftLine(page, `${date} 09:00 to 18:00`, date, '18:00', 'Read by rules');
      if (date === '2026-11-03') await picture(page, info, 4, field(page, 'Unpaid break'));
      await saveReadShift(page, '9:00 AM to 6:00 PM');
    }

    await button(page, 'More').click();
    await button(page, 'Ledger').click();
    const row = page.getByRole('row', { name: /Shift from a typed line/ });
    await expect(row.getByRole('cell')).toHaveText(['1', '0', '0', '0']);
    await picture(page, info, '04-ledger', row, row);
    await button(page, 'Back').click();
    await button(page, 'Week').click();
    expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
  });

  await test.step('Check a written break offline and leave it unsaved', async () => {
    await readShiftLine(page, 'Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch',
      '2026-11-17', '17:30', 'Read by rules', '30');
    await picture(page, info, 'written-break', field(page, 'Unpaid break'), words(page, 'Type a line about your shift'));
    await button(page, 'Back').click();
  });

  await test.step('5. Read and check the pay stub offline', async () => {
    await script(page, stub, {
      period_start: { value: '2026-11-02', quote: 'Start 2026-11-02' },
      period_end: { value: '2026-11-15', quote: 'End 2026-11-15' },
      regular_hours: { value: 32, quote: 'Regular 32.00' },
      overtime_hours: { value: 0, quote: 'Overtime 0.00' },
      rate: { value: 15, quote: 'Rate $15.00' },
      gross: { value: 480, quote: 'Gross pay $480.00' },
    });
    await pasteStub(page, stub);
    await expect(page.locator('main').getByText('On this device', { exact: true })).toBeVisible();
    await expect(field(page, 'Regular hours')).toHaveValue('32');
    await button(page, 'Check pay stub').click();
    const verdict = page.locator('section.verdict');
    await expect(verdict).toBeVisible();
    for (const fact of gapFacts) await expect(verdict.getByText(fact, { exact: true })).toBeVisible();
    await picture(page, info, 5, verdict);
    await expect(preview(page)).toHaveCount(0);
    expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
    await context.setOffline(false);
    await button(page, 'Back').click(); // the verdict is a task screen: no tab bar until Back
    await button(page, 'Week').click();
    await expect(heading(page, 'Week')).toBeVisible();
  });

  await test.step('6. Turn on Cloud help', async () => {
    await enableCloud(page, false);
    const toggle = page.getByRole('switch', { name: 'Cloud help', exact: true });
    await picture(page, info, 6, toggle, toggle);
    await button(page, 'Week').click();
  });

  await test.step('7. Read a page into rule cards', async () => {
    await script(page, rulePage.text, rulePage.answer);
    await enterRulePage(page, rulePage.text, rulePage.source);
    const sheet = preview(page);
    await expect(sheet.getByText(rulePage.text, { exact: false })).toBeVisible();
    await sheet.getByRole('button', { name: 'Send', exact: true }).click();
    const card = page.getByRole('article').filter({ hasText: rulePage.quote });
    await expect(card.getByRole('heading', { name: rulePage.heading })).toBeVisible();
    await expect(card).toContainText(rulePage.source);
    await expect(card.getByText('In the cloud', { exact: true })).toBeVisible();
    await picture(page, info, 7, card, card);
    await expect.poll(() => activity(page)).toEqual({ jobs: 1, cloudCalls: 1 });
  });

  await test.step('8. Draft a note to payroll', async () => {
    await button(page, 'Back').click();
    await button(page, 'Stubs').click();
    await page.getByRole('button', { name: /Nov 2 to Nov 15/ }).click();
    await button(page, 'Write to payroll').click();
    await script(page, '"polite"', { subject: strings['s10.builtin_subject'], body: strings['s10.builtin_body'] });
    await button(page, 'Write').click();
    await preview(page).getByRole('button', { name: 'Send', exact: true }).click();
    const subject = field(page, 'Subject');
    await expect(subject).toHaveValue('Hours for Nov 2 to Nov 15');
    await expect(field(page, 'Note')).toHaveValue(/\$52\.50/);
    await expect(page.locator('main').getByText('In the cloud', { exact: true })).toBeVisible();
    await picture(page, info, 8, subject);
    await expect.poll(() => activity(page)).toEqual({ jobs: 1, cloudCalls: 2 });
  });
});


