import { defineConfig } from 'vitest/config';
import { dirname, join } from 'node:path';
import { kitEntry } from '../../kit-path.mjs';

export default defineConfig({
  resolve: {
    alias: { '@kit/testing': join(dirname(kitEntry), 'testing.ts') },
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
