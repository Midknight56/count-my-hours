// A phone model answered "1. **Circle**" on the model screen's Try it, and the screen showed the asterisks (Pixel,
// 25 Nov 2026). A model's own words are shown as plain text, on Try it and in a payroll note.
import { expect, test } from '@playwright/test';

test('Try it shows the model answer without markdown marks', async ({ page }) => {
  const answer = encodeURIComponent('1. **Circle**\n2. *Square*');
  await page.goto(`/?fake=1&seed=workspace&device=available&answer=${answer}#/model`);
  await page.getByRole('button', { name: 'Try it' }).click();
  const shown = page.locator('[data-try] .pre-line');
  await expect(shown).toBeVisible();
  expect(await shown.textContent()).toBe('1. Circle\n2. Square');
});

test('a payroll note from the model shows without markdown marks', async ({ page }) => {
  await page.goto('/?fake=1&seed=punch&device=available&cloud=0#/verdict');
  await page.getByRole('button', { name: 'Write to payroll' }).click();
  const note = page.locator('[data-screen="S10"]');
  await expect(note.getByRole('button', { name: 'Write', exact: true })).toBeVisible();
  await page.evaluate(() => {
    (window as any).__shell.demo.scripts.push({ match: '', steps: [{ text: JSON.stringify({
      subject: '## Hours for **{{PERIOD}}**',
      body: 'Hello **{{EMPLOYER}}**,\n\n- I logged {{HOURS_LOGGED}} and was paid {{HOURS_PAID}}.\n'
        + '- The gap is *{{GAP_HOURS}}* ({{GAP_MONEY}}).\n\nThank you,\n`{{NAME}}`',
    }) }] });
  });
  await note.getByRole('button', { name: 'Write', exact: true }).click();
  const subject = note.getByLabel('Subject');
  await expect(subject).toHaveValue(/^Hours for /);
  const words = await note.locator('textarea').first().inputValue();
  expect(words).toContain('• I logged ');
  expect(`${await subject.inputValue()}\n${words}`).not.toMatch(/\*|#|`|\{\{/);
});
