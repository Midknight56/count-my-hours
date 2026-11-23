import { defineConfig, mergeConfig } from 'vite';
import config from '../../vite.config.ts';

const mode = process.env.JUDGE_GUARD_OFF;
const shiftGuard = 'if (firstQuoteEnd < 0 || timeQuoteEnd(line, quotes.end, end, firstQuoteEnd) < 0) return null;';
const stubGuard = 'return sourceText === undefined || sourceText.includes(field.quote) ? field.quote : null;';
const consentGuard = "if (approval !== 'send' || !cloudOpen() || store !== app.store || workspace.id !== app.repo.snap().workspace?.id) return null;";

const changes = {
  shift: { path: '/shared/logic/shiftCheck.ts', guard: shiftGuard, replacement: '' },
  stub: { path: '/shared/logic/stubCheck.ts', guard: stubGuard, replacement: 'return field.quote;' },
  offline: { path: '/web/src/logic/rules.ts', guard: consentGuard, replacement: consentGuard.replace("approval !== 'send' || ", '') },
  consent: { path: '/web/src/logic/rules.ts', guard: consentGuard, replacement: consentGuard.replace("approval !== 'send' || ", '') },
};
const change = changes[mode as keyof typeof changes];
if (!change) throw new Error('Set JUDGE_GUARD_OFF to shift, stub, offline, or consent.');

export default mergeConfig(config, defineConfig({
  plugins: [{
    name: 'judge-guard-check',
    enforce: 'pre',
    transform(code, id) {
      if (!id.replaceAll('\\', '/').endsWith(change.path)) return;
      if (code.split(change.guard).length !== 2) this.error('Expected exactly one guard to change.');
      return code.replace(change.guard, change.replacement);
    },
  }],
}));
