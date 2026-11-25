import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

// A hook is called at the top of its component, on every draw. One called inside the markup runs only when that branch
// is drawn (the top bar's name fit ran only while there was no Back).
const src = fileURLToPath(new URL('../../src', import.meta.url));
const files = (dir: string): string[] => readdirSync(dir, { withFileTypes: true })
  .flatMap((e) => e.isDirectory() ? files(join(dir, e.name)) : e.name.endsWith('.tsx') ? [join(dir, e.name)] : []);

describe('hooks', () => {
  it('are never called inside the markup of a ref', () => {
    const found = files(src).flatMap((path) => readFileSync(path, 'utf8').split('\n')
      .flatMap((line, i) => /ref=\{use[A-Z]\w*\s*(<[^>()]*>)?\(/.test(line) ? [`${path.slice(src.length + 1)}:${i + 1}`] : []));
    expect(found).toEqual([]);
  });
});
