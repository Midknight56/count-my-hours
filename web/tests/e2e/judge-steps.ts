import { expect, type Page } from '@playwright/test';
import rules from '../../../shared/fixtures/ai/f4_good.json' with { type: 'json' };

export const button = (page: Page, name: string) => page.getByRole('button', { name, exact: true });
export const field = (page: Page, name: string) => page.getByLabel(name, { exact: true });
export const words = (page: Page, value: string) => page.getByText(value, { exact: true });
export const preview = (page: Page) => page.getByRole('dialog', { name: 'What goes up' });

export async function script(page: Page, match: string, answer: unknown) {
  await page.evaluate(({ match, text }) => {
    const shell = (window as Window & { __shell?: { demo: { scripts: unknown[] } } }).__shell!;
    shell.demo.scripts.push({ match, steps: [{ text }, { text }] });
  }, { match, text: JSON.stringify(answer) });
}

export async function activity(page: Page) {
  return page.evaluate(() => {
    const shell = (window as Window & { __shell?: {
      state: { jobs: unknown[] };
      demo: { calls: { source: string }[] };
    } }).__shell!;
    return { jobs: shell.state.jobs.length, cloudCalls: shell.demo.calls.filter(call => call.source === 'cloud').length };
  });
}

export async function enableCloud(page: Page, returnHome = true) {
  await button(page, 'More').click();
  const toggle = page.getByRole('switch', { name: 'Cloud help', exact: true });
  await expect(toggle).not.toBeChecked();
  await toggle.click();
  await button(page, 'Continue').click();
  await button(page, 'Yes').click();
  await field(page, 'Where do you live?').selectOption({ label: 'United States' });
  await button(page, 'Continue').click();
  await expect(toggle).toBeChecked();
  if (returnHome) await button(page, 'Week').click();
}

export async function enterRulePage(page: Page, text: string = rules.text, source = 'Example source') {
  // Rules lives on More (the Week screen has no button for it).
  await button(page, 'More').click();
  await button(page, 'Rules').click();
  await button(page, 'Add an official page').click();
  await field(page, 'Source').fill(source);
  await field(page, 'Page text').fill(text);
  await button(page, 'Read page').click();
}

export async function pasteStub(page: Page, text: string) {
  await button(page, 'Check a pay stub').click();
  await button(page, 'Paste').click();
  await field(page, 'Paste your pay stub').fill(text);
  await button(page, 'Paste').last().click();
  await expect(words(page, 'Check these fields against your stub.')).toBeVisible();
}

export const shiftAnswer = (day: string, end: string) => ({
  shifts: [{ day_ref: day, start: '09:00', end, break_min: 0, quotes: { start: '09:00', end } }],
});



export async function readShiftLine(page: Page, line: string, date: string, end: string, source: string, pause = '0') {
  await button(page, 'Add a shift').click();
  await field(page, 'Type a line about your shift').fill(line);
  await button(page, 'Read shift').click();
  await expect(page.locator('main').getByText(source, { exact: true })).toBeVisible();
  await expect(field(page, 'Date')).toHaveValue(date);
  await expect(field(page, 'Start')).toHaveValue('09:00');
  await expect(field(page, 'End')).toHaveValue(end);
  await expect(field(page, 'Unpaid break')).toHaveValue(pause);
  await expect(preview(page)).toHaveCount(0);
}

export async function saveReadShift(page: Page, range: string) {
  await button(page, 'Save').click();
  await expect(page.getByRole('heading', { name: 'Shift', exact: true })).toBeVisible();
  await expect(words(page, range)).toBeVisible();
  await button(page, 'Back').click();
}
