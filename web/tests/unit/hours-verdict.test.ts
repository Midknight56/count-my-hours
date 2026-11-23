import { expect, it } from 'vitest';
import type { Shift } from '@shared/logic/record';

const modules = import.meta.glob<{
  verdictView: (input: {
    shifts: Shift[];
    period: { start: string; end: string };
    weekStart: number;
    rule: { kind: 'weekly'; threshold_hours: number; multiplier: number };
    rateCents: number;
    currency: string;
    rounding: 15;
    timeZone: string;
    stub: { regular_minutes: number | null; overtime_minutes: number | null; gross_cents: number | null };
  }) => { line: string; overtimeMinutes: number; roundingLine: string };
}>('../../src/logic/verdict.ts');

const shifts: Shift[] = [
  ['2026-11-02', '17:30'], ['2026-11-03', '18:00'],
  ['2026-11-09', '18:00'], ['2026-11-10', '18:00'],
].map(([date, end], i) => ({
  id: String(i), date: date!, start: date + 'T09:00:00+00:00', end: date + 'T' + end + ':00+00:00',
  unpaid_break_min: 0, source: 'picker', entered_at: date + 'T19:00:00Z', planned: false, note: '', struck: false,
}));

it.each([
  [1920, 'Paid 32 h. You logged 35.5 h. $52.50 short.'],
  [2128, 'Match.'],
  [null, 'Cannot tell.'],
])('presents the verdict for %s paid minutes', async (regular_minutes, line) => {
  const load = modules['../../src/logic/verdict.ts'];
  expect(load, 'S09 verdict view is missing').toBeTypeOf('function');
  const { verdictView } = await load!();
  expect(verdictView({
    shifts, period: { start: '2026-11-02', end: '2026-11-15' }, weekStart: 1,
    rule: { kind: 'weekly', threshold_hours: 40, multiplier: 1.5 },
    rateCents: 1500, currency: 'USD', rounding: 15, timeZone: 'UTC',
    stub: { regular_minutes, overtime_minutes: 0, gross_cents: null },
  })).toMatchObject({
    line, overtimeMinutes: 0, roundingLine: 'With 15 min rounding: 35.5 h, $532.50.',
  });
});
