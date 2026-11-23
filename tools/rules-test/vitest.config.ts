import { defineConfig } from 'vitest/config';

export default defineConfig({
  resolve: {
    dedupe: ['firebase', '@firebase/app', '@firebase/firestore', '@firebase/auth', '@firebase/component', '@firebase/util'],
  },
  test: {
    include: ['tools/rules-test/**/*.test.ts'],
    testTimeout: 20000,
    hookTimeout: 30000,
    fileParallelism: false,
    reporters: process.env.RULES_CONTROL === '1' ? [['json', { stdout: true }]] : ['default'],
  },
});
