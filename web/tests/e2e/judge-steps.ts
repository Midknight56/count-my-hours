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
  if (returnHome) await button(page, 'Home').click();
}

export async function enterRulePage(page: Page) {
  await button(page, 'Rules').click();
  await button(page, 'Add an official page').click();
  await field(page, 'Source').fill('Example source');
  await field(page, 'Page text').fill(rules.text);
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



