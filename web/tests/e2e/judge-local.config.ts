import { defineConfig } from '@playwright/test';
import config from '../../playwright.config';

const out = process.env.JUDGE_GUARD_OFF ? 'dist-e2e/guard' : 'dist-e2e';
const guardConfig = process.env.JUDGE_GUARD_OFF ? ' --config tests/e2e/judge-guards.vite.ts' : '';

export default defineConfig({
  ...config,
  testDir: '.',
  globalSetup: '../../../tools/gates/playwright_guard.mjs',
  use: { ...config.use, baseURL: 'http://127.0.0.1:14212' },
  webServer: {
    command: `npx vite build${guardConfig} --mode e2e --outDir ${out} && npx vite preview --mode e2e --outDir ${out} --port 14212 --strictPort --host 127.0.0.1`,
    cwd: '../..',
    url: 'http://127.0.0.1:14212',
    reuseExistingServer: false,
    timeout: 120_000,
  },
});
