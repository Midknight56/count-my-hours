import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repo = fileURLToPath(new URL('../..', import.meta.url));
const args = process.argv.slice(2);
if (args.length > 1 || (args.length === 1 && args[0] !== '--staged')) {
  throw new Error('Usage: node tools/test/fresh-clone.mjs [--staged]');
}

const env = { ...process.env, GAME_GUARD_ALLOW: '1' };
for (const name of Object.keys(env)) {
  if (name.toUpperCase() === 'HYBRID_KIT') delete env[name];
}

function run(command, args, cwd, options = {}) {
  const result = spawnSync(command, args, { cwd, env, stdio: 'inherit', ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    const label = command === 'cmd.exe' ? args.slice(2).join(' ') : `${command} ${args[0]}`;
    throw new Error(`${label} failed (${result.signal ?? result.status})`);
  }
  return result.stdout;
}

function npm(args, cwd, options) {
  if (process.platform === 'win32') return run('cmd.exe', ['/d', '/c', 'npm', ...args], cwd, options);
  return run('npm', args, cwd, options);
}

const scratch = mkdtempSync(resolve(tmpdir(), 'hours-clone-'));
const clone = join(scratch, 'app');
try {
  run('git', ['clone', '--quiet', '--no-local', '--no-tags', '--single-branch', repo, clone], scratch);
  if (args[0] === '--staged') {
    // Check the proposed Git contents before a commit is made.
    const patch = run('git', ['diff', '--cached', '--binary', 'HEAD'], repo, {
      stdio: ['ignore', 'pipe', 'inherit'], maxBuffer: 32 * 1024 * 1024,
    });
    run('git', ['apply', '--index', '--allow-empty', '-'], clone, {
      input: patch, stdio: ['pipe', 'inherit', 'inherit'],
    });
  }
  for (const installArgs of [['ci'], ['--prefix', 'web', 'ci']]) {
    console.log(`Running npm ${installArgs.join(' ')} in the clone`);
    npm(installArgs, clone, { stdio: 'ignore' });
  }
  console.log('Running the web typecheck in the clone');
  npm(['exec', '--', 'tsc', '--noEmit', '-p', 'tsconfig.json'], join(clone, 'web'));
  console.log('Fresh clone web typecheck passed');
} finally {
  rmSync(scratch, { recursive: true });
}
