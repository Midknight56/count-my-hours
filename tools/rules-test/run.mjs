import { spawnSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { delimiter, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const vitest = ['node_modules/vitest/vitest.mjs', 'run', '--config', 'tools/rules-test/vitest.config.ts'];

function verifyAllowAll() {
  const control = spawnSync(process.execPath, vitest, {
    cwd: root, encoding: 'utf8',
    env: { ...process.env, RULES_CONTROL: '1', RULES_FILE: join(root, 'tools/rules-test/allow-all.rules') },
  });
  if (control.error) throw control.error;
  let report;
  try {
    report = JSON.parse(control.stdout);
  } catch (error) {
    throw new Error('Could not read the allow-all test report:\n' + control.stderr, { cause: error });
  }
  const tests = report.testResults.flatMap((suite) => suite.assertionResults);
  const refusals = tests.filter((test) => test.title.startsWith('refuses '));
  const failedForAllowing = (test) => test.status === 'failed'
    && test.failureMessages.some((message) =>
      message.includes('All refusal requests succeeded') || message.includes('Expected request to fail, but it succeeded.'));
  if (control.status !== 1 || refusals.length === 0 || tests.length !== report.numTotalTests
    || report.numFailedTests !== refusals.length
    || tests.some((test) => test.title.startsWith('refuses ') ? !failedForAllowing(test) : test.status !== 'passed')) {
    throw new Error('Unexpected allow-all results:\n' + control.stdout + '\n' + control.stderr);
  }
  for (const test of refusals) console.log('Denied by rules, allowed by allow-all: ' + test.title);
  console.log('Allow-all check: ' + refusals.length + ' refusal tests failed as expected.');
}

if (process.argv.includes('--inside-emulator')) {
  const test = spawnSync(process.execPath, [...vitest, '--silent=passed-only'], {
    cwd: root, stdio: 'inherit',
    env: { ...process.env, RULES_CONTROL: '0', RULES_FILE: join(root, 'firebase/firestore.rules') },
  });
  if (test.error) throw test.error;
  process.exitCode = test.status ?? 1;
  if (test.status === 0) verifyAllowAll();
} else {
  const require = createRequire(import.meta.url);
  const firebase = require.resolve('firebase-tools/lib/bin/firebase.js');
  const env = { ...process.env };
  if (env.JAVA_HOME) env.PATH = join(env.JAVA_HOME, 'bin') + delimiter + env.PATH;
  const result = spawnSync(process.execPath, [firebase, 'emulators:exec',
    '--only', 'auth,firestore', '--project', 'demo-count-my-hours', 'node tools/rules-test/run.mjs --inside-emulator'], {
    cwd: root, stdio: 'inherit', env,
  });
  if (result.error) throw result.error;
  process.exitCode = result.status ?? 1;
}
