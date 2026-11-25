import { expect, test } from '@playwright/test';

// Pixel walk, 24 Nov 2026: Start on the setup screen was off with no word on why. The reason now shows under it, in the
// app's own words, while the workspace name is empty.
test('setup says why Start is off', async ({ page }) => {
  await page.goto('/?fake=1#/setup');
  const start = page.getByRole('button', { name: 'Start', exact: true });
  await expect(start).toBeDisabled();
  await expect(page.getByText('Enter a workspace name.')).toBeVisible();
  await page.getByLabel('Workspace name').fill('My shifts');
  await expect(page.getByText('Enter a workspace name.')).toHaveCount(0);
  await expect(start).toBeEnabled();
});
