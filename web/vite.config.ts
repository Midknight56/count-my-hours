import { defineConfig } from 'vite';
import preact from '@preact/preset-vite';
import { fileURLToPath } from 'node:url';
import { readFileSync } from 'node:fs';
import { privacyPlugin } from './privacy-page.mjs';
import { swPlugin } from './kit/swBuild.mjs';
import { requireKeys } from './kit/requireKeys.mjs';
import { themePlugin } from '../tools/theme.mjs';

const r = (p: string) => fileURLToPath(new URL(p, import.meta.url));

// A production build (the one deployed for judges) stops when a Firebase key is missing; tools/gates/prod_guard.mjs
// proves it, and that the demo model stays out of it (release_gate runs it).
const REQUIRED_KEYS = ['VITE_FIREBASE_API_KEY', 'VITE_FIREBASE_APP_ID', 'VITE_FIREBASE_AUTH_DOMAIN', 'VITE_FIREBASE_PROJECT_ID', 'VITE_RECAPTCHA_ENTERPRISE_SITE_KEY'];

// Count My Hours' own colour roles (the 24 Nov 2026 punch card: the card, its ink and the short-day words). The kit theme
// tool writes only the shared roles, so this writes these from the same theme.json, light and dark. A role the file does
// not have is left out, and hours.css falls back to a shared role.
const CMH_ROLES = ['punch', 'punch_ink', 'punch_gap'];
function cmhColours() {
  const id = 'virtual:cmh-colours.css';
  const file = r('../shared/tables/theme.json');
  // --punch-edge: the card's edge is its ink on a light page and its own colour on a dark one.
  const block = (set: Record<string, string> | undefined, edge: string) => CMH_ROLES.filter((role) => /^#[\da-f]{6}$/i.test(set?.[role] ?? ''))
    .map((role) => `--${role.replace('_', '-')}: ${set![role]};`).concat(/^#[\da-f]{6}$/i.test(set?.[edge] ?? '') ? [`--punch-edge: ${set![edge]};`] : []).join(' ');
  return {
    name: 'cmh-colours',
    resolveId: (source: string) => (source === id ? `\0${id}` : undefined),
    load(source: string) {
      if (source !== `\0${id}`) return;
      this.addWatchFile(file);
      let palette: { light?: Record<string, string>; dark?: Record<string, string> } = {};
      try {
        const theme = JSON.parse(readFileSync(file, 'utf8'));
        palette = theme.palettes?.[theme.default] ?? {};
      } catch { /* no app theme: the shell theme alone, and hours.css falls back */ }
      const light = block(palette.light, 'punch_ink');
      const dark = block(palette.dark, 'punch');
      return `${light ? `:root { ${light} }` : ''}${dark ? `
@media (prefers-color-scheme: dark) { :root { ${dark} } }` : ''}
`;
    },
  };
}

export default defineConfig({
  plugins: [requireKeys({ keys: REQUIRED_KEYS, envDir: r('..') }), preact(), themePlugin(), cmhColours(), privacyPlugin({ policyPath: r('../PRIVACY.md'), appName: JSON.parse(readFileSync(r('../shared/tables/app.json'), 'utf8')).app_name }), swPlugin({ name: 'count-my-hours' })],
  envDir: r('..'),
  resolve: { alias: { '@kit': r('./kit/index.ts'), '@shared': r('../shared') } },
  server: { port: 5173, strictPort: true, fs: { allow: [r('..')] } },
  build: { target: 'es2022', sourcemap: false },
  test: { include: ['tests/unit/**/*.test.ts'], environment: 'node',
    // The app tests boot the whole app in Node; 5 s was too short on a busy machine.
    testTimeout: 20000 },
});
