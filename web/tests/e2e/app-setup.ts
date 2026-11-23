import { expect, type Page } from '@playwright/test';

export const homeHeading = 'Week';

export async function completeSetup(page: Page) {
  const screen = page.locator('[data-screen="S2"]');
  await screen.getByLabel('Workspace name').fill('My job');
  await screen.getByLabel('Pay rate', { exact: true }).fill('15');
  await screen.getByLabel('Pay period', { exact: true }).selectOption('biweekly');
  await screen.getByLabel('First day of the pay period').fill('2026-11-02');
  await screen.getByLabel('First day of the work week').selectOption('1');
  await screen.getByRole('button', { name: 'Start', exact: true }).click();
  await expect(page.locator('[data-screen="S3"]').getByRole('heading', { name: homeHeading, exact: true })).toBeVisible();
}
