import { expect, test, type Locator, type Page, type TestInfo } from '@playwright/test';
import { fileURLToPath } from 'node:url';
import rules from '../../../shared/fixtures/ai/f4_good.json' with { type: 'json' };
import strings from '../../../shared/tables/strings.domain.en.json' with { type: 'json' };
import { completeSetup } from './app-setup';
import { activity, button, enableCloud, enterRulePage, field, pasteStub, preview, script, shiftAnswer, words } from './judge-steps';

const stub = 'Start 2026-11-02\nEnd 2026-11-15\nRegular 32.00\nOvertime 0.00\nRate $15.00\nGross pay $480.00';
const gap = 'Paid 32 h. You logged 35.5 h. $52.50 short.';
const heading = (page: Page, name: string) => page.getByRole('heading', { name, exact: true });

async function picture(page: Page, info: TestInfo, step: number, target: Locator) {
  await target.scrollIntoViewIfNeeded();
  const name = String(step).padStart(2, '0');
  await page.screenshot({
    path: fileURLToPath(new URL(`../../../docs/screens/${info.project.name}/${name}.png`, import.meta.url)),
    scale: 'css',
  });
}

test('a judge can read shifts and a stub offline, then read rules and draft a note in the cloud', async ({ page, context }, info) => {
  await page.setViewportSize(info.project.name === 'phone' ? { width: 390, height: 844 } : { width: 1280, height: 800 });
  await page.clock.setFixedTime(new Date('2026-11-16T12:00:00Z'));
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
    await field(page, 'Your name').fill('Alex');
    await field(page, 'Employer name').fill('Payroll');
    await completeSetup(page);
    await picture(page, info, 2, heading(page, 'Week'));
  });

  await test.step('3. Read and save four shifts offline', async () => {
    await context.setOffline(true);
    await expect(words(page, 'Offline')).toBeVisible();
    for (const [date, end] of [['2026-11-02', '17:30'], ['2026-11-03', '18:00'], ['2026-11-09', '18:00'], ['2026-11-10', '18:00']]) {
      const line = `${date} 09:00 to ${end}`;
      await script(page, line, shiftAnswer(date!, end!));
      await button(page, 'Add a shift').click();
      await field(page, 'Type a line about your shift').fill(line);
      await button(page, 'Read shift').click();
      await expect(field(page, 'End')).toHaveValue(end!);
      const device = page.locator('main').getByText('On this device', { exact: true });
      await expect.soft(device).toBeVisible();
      if (date === '2026-11-02') await picture(page, info, 3, heading(page, 'Add shift'));
      await button(page, 'Save').click();
      await expect(heading(page, 'Shift')).toBeVisible();
      await expect(words(page, end === '17:30' ? '9:00 AM to 5:30 PM' : '9:00 AM to 6:00 PM')).toBeVisible();
      await button(page, 'Back').click();
    }
    await expect(preview(page)).toHaveCount(0);
    expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
  });

  await test.step('4. Read and check the pay stub offline', async () => {
    await script(page, stub, {
      period_start: { value: '2026-11-02', quote: 'Start 2026-11-02' },
      period_end: { value: '2026-11-15', quote: 'End 2026-11-15' },
      regular_hours: { value: 32, quote: 'Regular 32.00' },
      overtime_hours: { value: 0, quote: 'Overtime 0.00' },
      rate: { value: 15, quote: 'Rate $15.00' },
      gross: { value: 480, quote: 'Gross pay $480.00' },
    });
    await pasteStub(page, stub);
    await expect.soft(page.locator('main').getByText('On this device', { exact: true })).toBeVisible();
    await expect(field(page, 'Regular hours')).toHaveValue('32');
    await button(page, 'Check pay stub').click();
    const verdict = words(page, gap);
    await expect(verdict).toBeVisible();
    await picture(page, info, 4, verdict);
    await expect(preview(page)).toHaveCount(0);
    expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
    await context.setOffline(false);
  });

  await test.step('5. Turn on Cloud help', async () => {
    await enableCloud(page, false);
    const toggle = page.getByRole('switch', { name: 'Cloud help', exact: true });
    await picture(page, info, 5, toggle);
    await button(page, 'Home').click();
  });

  await test.step('6. Read a page into rule cards', async () => {
    await script(page, rules.text, rules.answer);
    await enterRulePage(page);
    const sheet = preview(page);
    await expect(sheet.getByText(rules.text, { exact: false })).toBeVisible();
    await sheet.getByRole('button', { name: 'Send', exact: true }).click();
    const card = page.getByRole('article').filter({ hasText: rules.expected[0]!.quote });
    await expect(card.getByRole('heading', { name: 'Pay stub' })).toBeVisible();
    await expect(card).toContainText('Example source');
    await expect.soft(card.getByText('In the cloud', { exact: true })).toBeVisible();
    await picture(page, info, 6, card);
    await expect.poll(() => activity(page)).toEqual({ jobs: 1, cloudCalls: 1 });
  });

  await test.step('7. Draft a note to payroll', async () => {
    await button(page, 'Back').click();
    await button(page, 'Pay stubs').click();
    await page.getByRole('button', { name: /Nov 2 to Nov 15/ }).click();
    await button(page, 'Write to payroll').click();
    await script(page, '"polite"', { subject: strings['s10.builtin_subject'], body: strings['s10.builtin_body'] });
    await button(page, 'Write').click();
    await preview(page).getByRole('button', { name: 'Send', exact: true }).click();
    const subject = field(page, 'Subject');
    await expect(subject).toHaveValue('Hours for Nov 2 to Nov 15');
    await expect(field(page, 'Note')).toHaveValue(/\$52\.50/);
    await expect.soft(page.locator('main').getByText('In the cloud', { exact: true })).toBeVisible();
    await picture(page, info, 7, subject);
    await expect.poll(() => activity(page)).toEqual({ jobs: 1, cloudCalls: 2 });
  });
});


