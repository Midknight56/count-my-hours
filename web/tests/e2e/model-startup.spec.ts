import { expect, test } from '@playwright/test';
import { completeSetup } from './app-setup';

test('the first screen opens while the browser model check is pending', async ({ page }) => {
  await page.addInitScript(() => {
    Object.defineProperty(globalThis, 'LanguageModel', {
      configurable: true,
      value: {
        availability: () => new Promise(() => {}),
        create: () => new Promise(() => {}),
      },
    });
  });

  await page.goto('/', { waitUntil: 'commit' });
  await expect(page.getByRole('heading', { name: 'Your hours, kept by you.', exact: true })).toBeVisible({ timeout: 1500 });

  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await completeSetup(page);
  await page.getByRole('button', { name: 'More', exact: true }).click();
  await page.getByRole('button', { name: 'On device model', exact: true }).click();
  await expect(page.getByText('Checking the on device model.', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Try it', exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Get the model', exact: true })).toHaveCount(0);

  await expect(page.getByText('Could not check the on device model. Try again.', { exact: true })).toBeVisible({ timeout: 7000 });
  await page.getByRole('button', { name: 'Check again', exact: true }).click();
  await expect(page.getByText('Checking the on device model.', { exact: true })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Try it', exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Get the model', exact: true })).toHaveCount(0);
});
