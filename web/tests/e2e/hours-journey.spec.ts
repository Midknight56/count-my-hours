import { expect, test, type Page } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import { measure } from './phone-layout.mjs';
import shiftRules from '../../../shared/fixtures/logic/shift_rules.json' with { type: 'json' };
import { activity } from './judge-steps';

const hourScreens = [
  'Set up your hours', 'Week', 'Add shift', 'Shift', 'Schedule photo', 'Pay stubs', 'Stub check',
  'Verdict', 'Note to payroll', 'Record', 'Rules',
];

async function checkScreen(page: Page, title: string) {
  const screen = page.getByRole('main');
  await expect(screen.getByRole('heading', { name: title, exact: true })).toBeVisible({ timeout: 3500 });
  expect(await screen.innerText()).not.toMatch(/\d{4}-\d{2}-\d{2}|\p{L}\s*[\u2010-\u2015-]\s*\p{L}/u);
  return screen;
}

async function setup(page: Page, query = '') {
  await page.clock.setFixedTime(new Date('2026-11-16T12:00:00Z'));
  await page.goto('/?fake=1' + query + '#/setup');
  const screen = await checkScreen(page, hourScreens[0]!);
  await screen.getByLabel('Workspace name').fill('My job');
  await screen.getByLabel('Pay rate', { exact: true }).fill('15');
  await screen.getByLabel('Pay period', { exact: true }).selectOption('biweekly');
  await screen.getByLabel('First day of the pay period').fill('2026-11-02');
  await screen.getByLabel('First day of the work week').selectOption('1');
  await screen.getByLabel('Your name').fill('Alex');
  await screen.getByLabel('Employer name').fill('Payroll');
  await screen.getByRole('button', { name: 'Start', exact: true }).click();
  await checkScreen(page, hourScreens[1]!);
}

async function open(page: Page, route: string, title: string) {
  await page.evaluate((path) => { location.hash = '#/' + path; }, route);
  return checkScreen(page, title);
}

async function saveStub(page: Page, start: string, end: string, hours: string) {
  const screen = await checkScreen(page, 'Stub check');
  await screen.getByRole('button', { name: 'Type', exact: true }).click();
  await screen.getByLabel('Period start').fill(start);
  await screen.getByLabel('Period end').fill(end);
  await screen.getByLabel('Regular hours').fill(hours);
  await screen.getByLabel('Overtime hours').fill('0');
  await screen.getByRole('button', { name: 'Check pay stub' }).click();
  return checkScreen(page, 'Verdict');
}

async function saveManualShift(page: Page, date: string, end: string) {
  const screen = await open(page, 'add-shift', 'Add shift');
  await screen.getByLabel('Date', { exact: true }).fill(date);
  await screen.getByLabel('Start', { exact: true }).fill('09:00');
  await screen.getByLabel('End', { exact: true }).fill(end);
  await screen.getByRole('button', { name: 'Save', exact: true }).click();
  await checkScreen(page, 'Shift');
}

test('two weeks of typed shifts, a short stub, a payroll note and an exported record', async ({ page }, info) => {
  await setup(page, '&device=available&cloud=0');
  const shiftDays = [
    ['2026-11-02', 'Monday', '17:30'], ['2026-11-03', 'Tuesday', '18:00'],
    ['2026-11-09', 'Monday', '18:00'], ['2026-11-10', 'Tuesday', '18:00'],
  ] as const;
  for (const [date, day, end] of shiftDays) {
    const screen = await open(page, 'add-shift', 'Add shift');
    const useDevice = date === '2026-11-02';
    const line = useDevice ? shiftRules.cases.find(({ name }) => name === 'dated judge model line')!.line
      : `${date} 09:00 to ${end}`;
    if (useDevice) await page.evaluate(({ date, end, line }) => {
      const { demo } = (window as Window & { __shell?: { demo: { scripts: unknown[] } } }).__shell!;
      demo.scripts.push({ match: line, steps: [{ text: JSON.stringify({
        shifts: [{ day_ref: date, start: '09:00', end, break_min: 0, quotes: { start: '09:00', end } }],
      }) }] });
    }, { date, end, line });
    await screen.getByLabel('Type a line about your shift').fill(line);
    await screen.getByRole('button', { name: 'Read shift' }).click();
    await expect(screen.getByText(useDevice ? 'On this device' : 'Read by rules', { exact: true })).toBeVisible();
    await screen.getByRole('button', { name: 'Save', exact: true }).click();
    const saved = await checkScreen(page, 'Shift');
    await expect(saved.getByText(day === 'Monday' && end === '17:30' ? '9:00 AM to 5:30 PM' : '9:00 AM to 6:00 PM')).toBeVisible();
  }
  const ledger = await open(page, 'ledger', 'Ledger');
  const answerCounts = ledger.locator('[data-feature="f1_shift"] td');
  await expect(answerCounts).toHaveText(['1', '0', '0', '0']);
  const schedule = await open(page, 'schedule-photo', 'Schedule photo');
  await expect(schedule.getByText('My name as written')).toBeVisible();
  const stubs = await open(page, 'pay-stubs', 'Pay stubs');
  await stubs.getByRole('button', { name: 'Add a stub', exact: true }).click();
  const verdict = await saveStub(page, '2026-11-02', '2026-11-15', '32');
  // The verdict line shows as its three sentences, each on its own line (the redesign's board).
  for (const fact of ['Paid 32 h.', 'You logged 35.5 h.', '$52.50 short.']) await expect(verdict.getByText(fact, { exact: true })).toBeVisible();
  await expect(verdict.getByText('Week of Nov 9')).toBeVisible();
  await verdict.getByRole('button', { name: 'Write to payroll' }).click();
  const note = await checkScreen(page, 'Note to payroll');
  await note.getByRole('button', { name: 'Write', exact: true }).click();
  await expect(note.getByLabel('Subject')).toHaveValue('Hours for Nov 2 to Nov 15');
  await note.getByRole('button', { name: 'Mark as sent' }).click();
  await page.reload();
  await expect(note.getByText('Sent', { exact: true })).toBeVisible();
  await expect((await open(page, 'pay-stubs', 'Pay stubs')).getByText('Nov 2 to Nov 15')).toBeVisible();
  await expect((await open(page, 'rules', 'Rules')).getByText('Read on Nov 22')).toBeVisible();
  const record = await open(page, 'record', 'Record');
  if (info.project.name === 'phone') expect(await measure(page)).toEqual([]);
  const csv = page.waitForEvent('download');
  await record.getByRole('button', { name: 'Export CSV' }).click();
  const csvText = await readFile((await (await csv).path())!, 'utf8');
  expect(csvText).toContain('Entered at');
  expect(csvText).toContain('2026-11-02');
  const pdf = page.waitForEvent('download');
  await record.getByRole('button', { name: 'Export PDF' }).click();
  expect((await readFile((await (await pdf).path())!)).subarray(0, 5).toString()).toBe('%PDF-');
});

test('judge rules step fills the written date, times and lunch without a model', async ({ page, context }) => {
  await setup(page, '&device=unavailable&cloud=0');
  const screen = await open(page, 'add-shift', 'Add shift');
  await context.setOffline(true);
  await screen.getByLabel('Type a line about your shift').fill('Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch');
  await screen.getByRole('button', { name: 'Read shift' }).click();
  await expect(screen.getByLabel('Date', { exact: true })).toHaveValue('2026-11-17');
  await expect(screen.getByLabel('Start', { exact: true })).toHaveValue('09:00');
  await expect(screen.getByLabel('End', { exact: true })).toHaveValue('17:30');
  await expect(screen.getByLabel('Unpaid break', { exact: false })).toHaveValue('30');
  await expect(screen.getByText('Read by rules')).toBeVisible();
  await expect(screen.getByText('On this device')).toHaveCount(0);
  expect(await page.evaluate(() => (window as Window & { __shell?: { demo: { calls: unknown[] } } }).__shell!.demo.calls)).toEqual([]);
  const ledger = await open(page, 'ledger', 'Ledger');
  await expect(ledger.getByText('Shift reads by rules use the line on this device and add no model answers to these counts.')).toBeVisible();
  await expect(ledger.locator('[data-feature="f1_shift"] td')).toHaveText(['0', '0', '0', '0']);
});

test('judge device step reads a line outside the rules while offline', async ({ page, context }) => {
  await setup(page, '&device=available&cloud=0');
  const screen = await open(page, 'add-shift', 'Add shift');
  const line = 'Started at 9 am and finished at 5 pm';
  await page.evaluate((match) => {
    const { demo } = (window as Window & { __shell?: { demo: { scripts: unknown[] } } }).__shell!;
    demo.scripts.push({ match, steps: [{ text: JSON.stringify({
      shifts: [{ day_ref: 'today', start: '09:00', end: '17:00', break_min: 0, quotes: { start: '9 am', end: '5 pm' } }],
    }) }] });
  }, line);
  await context.setOffline(true);
  await screen.getByLabel('Type a line about your shift').fill(line);
  await screen.getByRole('button', { name: 'Read shift' }).click();
  await expect(screen.getByText('On this device')).toBeVisible();
  await expect(screen.getByText('Read by rules')).toHaveCount(0);
  await expect(screen.getByLabel('Start', { exact: true })).toHaveValue('09:00');
  await expect(screen.getByLabel('End', { exact: true })).toHaveValue('17:00');
  expect(await page.evaluate(() => (window as Window & { __shell?: {
    demo: { calls: { source: string }[] };
  } }).__shell!.demo.calls.map(({ source }) => source))).toEqual(['device']);
});

test('manual fallbacks and the forty hour line work offline', async ({ page, context }) => {
  await setup(page, '&device=available&cloud=0');
  const add = await open(page, 'add-shift', 'Add shift');
  await page.evaluate(() => {
    (window as Window & { __shell?: { demo: { scripts: unknown[] } } }).__shell!.demo.scripts.push({
      match: 'Worked a long shift', steps: [{ text: '{"shifts":[]}' }],
    });
  });
  await add.getByLabel('Type a line about your shift').fill('Worked a long shift');
  await add.getByRole('button', { name: 'Read shift' }).click();
  await expect(add.getByText('Could not read that line. Pick the times by hand.')).toBeVisible();
  await expect(add.getByLabel('Start', { exact: true })).toBeFocused();
  await page.evaluate(() => {
    (window as Window & { __shell?: { demo: { state: string } } }).__shell!.demo.state = 'unavailable';
  });
  await context.setOffline(true);
  await expect(page.locator('[data-chip="signal"], [data-chip="status"]')).toContainText('Offline');
  for (const day of [2, 3, 4, 5, 6]) await saveManualShift(page, '2026-11-0' + day, '17:00');
  const stub = await open(page, 'stub-check', 'Stub check');
  await stub.getByRole('button', { name: 'Photo', exact: true }).click();
  await expect(stub.getByText('Type the fields from your stub.')).toBeVisible();
  const verdict = await saveStub(page, '2026-11-02', '2026-11-15', '40');
  await expect(verdict.getByText('Match.', { exact: true })).toBeVisible();
  // The totals are rows in one list card (the redesign): the label at the left, the number in the row's value.
  const overtime = verdict.getByRole('listitem').filter({ hasText: 'Overtime hours' });
  await expect(overtime.locator('.row-value')).toHaveText('0');
  expect(await activity(page)).toEqual({ jobs: 0, cloudCalls: 0 });
});
