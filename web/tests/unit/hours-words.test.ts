import { expect, it } from 'vitest';
import domain from '@shared/tables/strings.domain.en.json';
import shell from '@shared/tables/strings.en.json';
import { features } from '../../src/ai/features';

const screenFiles = import.meta.glob('../../src/screens/S*.tsx', { query: '?raw', import: 'default', eager: true });
const words = { ...shell, ...domain };
const accusations = /\bwage[\s-]+theft\b|\b(?:broke|broken|violated)\s+(?:a|the)\s+law\b/i;
const screens = [
  'S02Setup', 'S03Week', 'S04AddShift', 'S05Shift', 'S06SchedulePhoto', 'S07PayStubs',
  'S08StubCheck', 'S09Verdict', 'S10PayrollNote', 'S11Record', 'S12Rules',
];
const ids = ['f1_shift', 'f2_schedule', 'f3_stub', 'f4_rules', 'f5_note'];

it('uses domain screen words without accusations', () => {
  expect(Object.values(words).filter((word) => accusations.test(word))).toEqual([]);
  for (const [i, name] of screens.entries()) {
    const source = screenFiles[`../../src/screens/${name}.tsx`];
    expect(source, name).toBeTypeOf('string');
    expect(source).toMatch(new RegExp(`s${String(i + 2).padStart(2, '0')}\\.`));
  }
});

it('has table labels for all five features in the shell consent and ledger screens', () => {
  expect(ids.map((id) => `up.feature_${id}`).filter((key) => !Object.hasOwn(words, key))).toEqual([]);
  expect(features.map(({ id }) => id)).toEqual(expect.arrayContaining(ids));
});
